import 'dart:convert';
import 'dart:io';

import 'package:cricket_engine/cricket_engine.dart';
import 'package:test/test.dart';

Map<String, dynamic> _json(String p) => jsonDecode(File(p).readAsStringSync()) as Map<String, dynamic>;

void main() {
  final pack = _json('assets/player_pack.json');

  Match game(String fmt, String a, String b) {
    final s = loadSquads(fmt, pack);
    final m = BallModel(fmt, s.means, _json('assets/base_rates.json'), _json('assets/calibration.json'));
    final w = formats[fmt]!.wicketCost;
    return Match(fmt, a, pickXi(s.byNation[a]!, w), b, pickXi(s.byNation[b]!, w), m, seed: 1);
  }

  test('the suggested plan covers the innings in pairs, within the rules, for every nation', () {
    for (final fmt in ['T20I', 'ODI', 'Test']) {
      final nations = loadSquads(fmt, pack).byNation.keys.toList();
      for (var i = 0; i < nations.length; i++) {
        final m = game(fmt, nations[i], nations[(i + 1) % nations.length]);
        final inn = m.current;
        final xi = m.teams[inn.bowling]!;
        final plan = suggestSpells(m.rules, xi, inn);
        String name(String id) => xi.firstWhere((p) => p.id == id).name;
        expect(plan.overs, m.rules.isTest ? 30 : m.rules.overs, reason: '$fmt ${inn.bowling}');
        expect(checkSpellPlan(m.rules, inn, plan, name), isEmpty, reason: '$fmt ${inn.bowling}');
        for (final s in plan.spells) {
          expect(s.a, isNot(s.b));
        }
      }
    }
  });

  test('a plan names the bowler of each over, ends taking turns', () {
    const plan = SpellPlan(0, [Spell('a', 'b', 3), Spell('c', 'd', 2)]);
    expect([for (var o = 0; o < 6; o++) plan.bowlerFor(o)], ['a', 'b', 'a', 'c', 'd', null]);
    expect(plan.planned, {'a': 2, 'b': 1, 'c': 1, 'd': 1});
    final rest = plan.remainingFrom(1);
    expect(rest.from, 1);
    expect([for (var o = 1; o < 5; o++) rest.bowlerFor(o)], ['b', 'a', 'c', 'd']);
    expect(SpellPlan.fromJson(jsonDecode(jsonEncode(rest.toJson())) as Map<String, dynamic>).bowlerFor(2), 'a');
  });

  test('the check finds two overs in a row, one bowler at both ends and too many overs', () {
    final m = game('T20I', 'India', 'Australia');
    final inn = m.current;
    final ids = [for (final p in spellPool(m.rules, m.teams[inn.bowling]!)) p.id];
    String name(String id) => id;
    final rows = checkSpellPlan(m.rules, inn, SpellPlan(0, [Spell(ids[0], ids[1], 3), Spell(ids[0], ids[2], 2)]), name);
    expect(rows.single, contains('two overs in a row'));
    expect(checkSpellPlan(m.rules, inn, SpellPlan(0, [Spell(ids[0], ids[0], 2)]), name).first, contains('both ends'));
    expect(
      checkSpellPlan(m.rules, inn, SpellPlan(0, [Spell(ids[0], ids[1], 10)]), name),
      contains('${ids[0]} would bowl 5 overs (the limit is 4).'),
    );
    expect(
      checkSpellPlan(m.rules, inn, SpellPlan(0, [Spell(ids[0], ids[1], 22)]), name),
      contains('The plan runs past over 20.'),
    );
  });
}

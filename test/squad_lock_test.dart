import 'dart:convert';
import 'dart:io';

import 'package:cricket_coach/game_data.dart';
import 'package:cricket_coach/session.dart';
import 'package:cricket_engine/cricket_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _read(String name) =>
    jsonDecode(File('packages/cricket_engine/assets/$name').readAsStringSync()) as Map<String, dynamic>;

void main() {
  late GameData data;
  setUpAll(() {
    data = GameData(_read('player_pack.json'), _read('base_rates.json'), _read('calibration.json'));
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('every nation has room for a 15-player squad and a replacement', () {
    for (final f in ['T20I', 'ODI', 'Test']) {
      for (final e in data.squads(f).byNation.entries) {
        expect(e.value.length, greaterThan(tournamentSquadSize), reason: '$f ${e.key}');
        final sq = pickSquad(e.value, formats[f]!.wicketCost);
        expect(validateSquad(sq, e.value), isNull, reason: '$f ${e.key}');
      }
    }
  });

  test('squads lock for the competition, replacements come from outside, and both save', () {
    final comp = Competition.tournament(tournamentById('asian')!, 'T20I', 'India', [
      'India',
      'Pakistan',
      'Sri Lanka',
      'Bangladesh',
    ], 7);
    final s = GameSession(data, comp: comp);
    final pool = s.poolFor('T20I', 'India');
    final mine = pickSquad(pool, formats['T20I']!.wicketCost);
    s.nameSquads(mine);
    for (final t in comp.teams) {
      expect(s.squadFor('T20I', t), hasLength(15), reason: t);
    }
    // the XI for a match comes only from the squad
    final xi = pickXi(s.availableFor('T20I', 'India'), formats['T20I']!.wicketCost);
    expect(xi.every((p) => s.squads['India']!.contains(p.id)), isTrue);

    final hurt = s.squadFor('T20I', 'India').first;
    s.fitness.out[hurt.id] = 2;
    final options = s.replacementsFor('T20I', 'India');
    expect(options, isNotEmpty);
    expect(options.any((p) => s.squads['India']!.contains(p.id)), isFalse);
    s.replace('India', hurt.id, options.first.id);
    expect(s.squads['India'], contains(options.first.id));
    expect(s.squads['India'], isNot(contains(hurt.id)));
    expect(s.squads['India'], hasLength(15));

    final back = GameSession.fromJson(jsonDecode(jsonEncode(s.toJson())) as Map<String, dynamic>, data);
    expect(back.squads['India'], s.squads['India']);
    expect(back.replacements.single.into, options.first.id);
  });
}

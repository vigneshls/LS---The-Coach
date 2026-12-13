import 'dart:math' as math;

import 'ai.dart';
import 'data.dart';
import 'match.dart';

/// Two bowlers sharing [overs] overs, one from each end. [a] bowls the spell's first over, then they take turns.
class Spell {
  final String a, b;
  final int overs;
  const Spell(this.a, this.b, this.overs);

  /// Who bowls over [k] of this spell, counting from 0.
  String bowlerAt(int k) => k.isEven ? a : b;

  /// Overs each bowler bowls in this spell.
  Map<String, int> get share => a == b ? {a: overs} : {a: (overs + 1) ~/ 2, b: overs ~/ 2};

  Map<String, dynamic> toJson() => {'a': a, 'b': b, 'n': overs};
  static Spell fromJson(Map<String, dynamic> j) => Spell(j['a'] as String, j['b'] as String, j['n'] as int);
}

/// A coach's plan of spells for one innings, starting at over [from] (counting from 0).
/// Overs after the last spell are left to the computer coach.
class SpellPlan {
  final int from;
  final List<Spell> spells;
  const SpellPlan(this.from, this.spells);

  int get overs => spells.fold(0, (s, x) => s + x.overs);

  /// The planned bowler for over [over], or null when the plan does not cover it.
  String? bowlerFor(int over) {
    var start = from;
    if (over < start) return null;
    for (final s in spells) {
      if (over < start + s.overs) return s.bowlerAt(over - start);
      start += s.overs;
    }
    return null;
  }

  /// The spell covering [over] and its first over, or null.
  (Spell, int)? spellAt(int over) {
    var start = from;
    if (over < start) return null;
    for (final s in spells) {
      if (over < start + s.overs) return (s, start);
      start += s.overs;
    }
    return null;
  }

  /// What is left of this plan from [over] on: the spell under way is cut to its remaining overs,
  /// with whoever bowls next first.
  SpellPlan remainingFrom(int over) {
    if (over <= from) return SpellPlan(over, List.of(spells));
    final out = <Spell>[];
    var start = from;
    for (final s in spells) {
      final end = start + s.overs;
      if (end > over) {
        if (start >= over) {
          out.add(s);
        } else {
          final k = over - start;
          out.add(k.isEven ? Spell(s.a, s.b, end - over) : Spell(s.b, s.a, end - over));
        }
      }
      start = end;
    }
    return SpellPlan(over, out);
  }

  /// Planned overs per bowler.
  Map<String, int> get planned {
    final m = <String, int>{};
    for (final s in spells) {
      s.share.forEach((id, n) => m[id] = (m[id] ?? 0) + n);
    }
    return m;
  }

  Map<String, dynamic> toJson() => {
    'from': from,
    'spells': [for (final s in spells) s.toJson()],
  };
  static SpellPlan fromJson(Map<String, dynamic> j) => SpellPlan(j['from'] as int, [
    for (final s in (j['spells'] as List).cast<Map<String, dynamic>>()) Spell.fromJson(s),
  ]);
}

/// Bowlers a coach would plan spells with, best first: everyone who bowls, padded to five.
List<Player> spellPool(FormatRules rules, List<Player> xi, {int atLeast = 5}) {
  var pool = xi.where((p) => p.bowls).toList();
  if (pool.length < atLeast) {
    final extra = xi.where((p) => !pool.contains(p)).toList()..sort((a, b) => a.crpb.compareTo(b.crpb));
    pool = [...pool, ...extra.take(atLeast - pool.length)];
  }
  return pool..sort((a, b) => bowlingValue(rules, b).compareTo(bowlingValue(rules, a)));
}

/// Why [plan] cannot be bowled as it stands in [inn], in plain words. Empty when it can.
List<String> checkSpellPlan(FormatRules rules, Innings inn, SpellPlan plan, String Function(String id) name) {
  final out = <String>[];
  var start = plan.from;
  String? prev = inn.oversDone == plan.from ? inn.lastBowler : null;
  for (final (i, s) in plan.spells.indexed) {
    if (s.overs < 1) out.add('Spell ${i + 1} has no overs.');
    if (s.a == s.b && s.overs > 1) out.add('Spell ${i + 1}: ${name(s.a)} cannot bowl from both ends.');
    if (prev != null && s.overs > 0 && s.a == prev) {
      out.add('Over ${start + 1}: ${name(s.a)} would bowl two overs in a row.');
    }
    if (s.overs > 0) prev = s.bowlerAt(s.overs - 1);
    start += s.overs;
  }
  if (!rules.isTest && start > rules.overs) out.add('The plan runs past over ${rules.overs}.');
  if (!rules.isTest) {
    plan.planned.forEach((id, n) {
      final total = (inn.bowlerOvers[id] ?? 0) + n;
      if (total > rules.bowlerCap) out.add('${name(id)} would bowl $total overs (the limit is ${rules.bowlerCap}).');
    });
  }
  return out;
}

/// The computer coach's suggested plan for the rest of [inn], in pairs, from the next over.
/// Limited overs: covers every over left, within the bowler cap. Tests: the next 30 overs, and
/// no bowler bowls two spells running.
SpellPlan suggestSpells(FormatRules rules, List<Player> xi, Innings inn) {
  final from = inn.oversDone;
  // a sixth option (a part-timer if need be) keeps the pairs flexible
  final pool = spellPool(rules, xi, atLeast: 6).take(6).toList();
  final value = {for (final p in pool) p.id: bowlingValue(rules, p)};
  final total = rules.isTest ? 30 : rules.overs - from;
  if (total <= 0 || pool.length < 2) return SpellPlan(from, const []);
  final lengths = rules.isTest ? [6, 8] : (rules.overs <= 20 ? [2, 4, 6] : [6, 8, 10, 12]);
  final cap = rules.isTest ? 1 << 20 : rules.bowlerCap;

  double weight(int over) => switch (rules.phaseOf(over)) {
    'powerplay' => 1.1,
    'death' => 1.25,
    _ => 1.0,
  };

  var beam = [
    _Partial([], {for (final p in pool) p.id: cap - (inn.bowlerOvers[p.id] ?? 0)}, inn.lastBowler, 0, 0),
  ];
  final done = <_Partial>[];
  while (beam.isNotEmpty) {
    final next = <_Partial>[];
    for (final st in beam) {
      final left = total - st.covered;
      final options = {...lengths.where((l) => l < left), if (left <= lengths.last) left};
      for (var i = 0; i < pool.length; i++) {
        for (var j = i + 1; j < pool.length; j++) {
          final x = pool[i].id, y = pool[j].id;
          if (st.spells.isNotEmpty) {
            // a new spell changes the pair; in Tests both bowlers get a rest
            final shared = {st.spells.last.a, st.spells.last.b}.intersection({x, y}).length;
            if (shared == 2 || (rules.isTest && shared > 0)) continue;
          }
          for (final l in options) {
            // the better bowler takes the extra over of an odd spell, unless that means two in a row
            var s = Spell(x, y, l);
            if (s.a == st.last) s = Spell(y, x, l);
            final q = Map.of(st.quota);
            var ok = true;
            s.share.forEach((id, n) {
              q[id] = q[id]! - n;
              if (q[id]! < 0) ok = false;
            });
            if (!ok) continue;
            final covered = st.covered + l;
            final rest = total - covered;
            // what is left must be bowlable in pairs: no one bowls much more than half of it
            if (!rules.isTest && q.values.fold(0, (a, n) => a + math.min(n, rest ~/ 2 + 2)) < rest) continue;
            // every change of pair costs a little, so spells run to a natural length
            var score = st.score - 0.25;
            for (var k = 0; k < l; k++) {
              score += weight(from + st.covered + k) * value[s.bowlerAt(k)]!;
            }
            final p = _Partial([...st.spells, s], q, s.bowlerAt(l - 1), covered, score);
            (covered == total ? done : next).add(p);
          }
        }
      }
    }
    next.sort((a, b) => (b.score / b.covered).compareTo(a.score / a.covered));
    beam = next.take(300).toList();
  }
  if (done.isEmpty) return SpellPlan(from, const []);
  done.sort((a, b) => b.score.compareTo(a.score));
  return SpellPlan(from, done.first.spells);
}

class _Partial {
  final List<Spell> spells;
  final Map<String, int> quota;
  final String? last;
  final int covered;
  final double score;
  _Partial(this.spells, this.quota, this.last, this.covered, this.score);
}

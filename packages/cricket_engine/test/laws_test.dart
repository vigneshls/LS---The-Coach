import 'dart:convert';
import 'dart:io';

import 'package:cricket_engine/cricket_engine.dart';
import 'package:test/test.dart';

Map<String, dynamic> _json(String p) => jsonDecode(File(p).readAsStringSync()) as Map<String, dynamic>;

final _pack = _json('assets/player_pack.json');
final _base = _json('assets/base_rates.json');
final _cal = _json('assets/calibration.json');
final _cache = <String, (Squads, BallModel)>{};

(Squads, BallModel) setup(String fmt) => _cache.putIfAbsent(fmt, () {
  final s = loadSquads(fmt, _pack);
  return (s, BallModel(fmt, s.means, _base, _cal));
});

Match play(String fmt, String a, String b, int seed, {Coach? coachA}) {
  final (s, m) = setup(fmt);
  final w = formats[fmt]!.wicketCost;
  return Match(
    fmt,
    a,
    pickXi(s.byNation[a]!, w),
    b,
    pickXi(s.byNation[b]!, w),
    m,
    seed: seed,
    coachA: coachA,
  ).playAll();
}

const pairs = [
  ['India', 'Australia'],
  ['England', 'Ireland'],
  ['Afghanistan', 'Zimbabwe'],
  ['Pakistan', 'New Zealand'],
];

/// A coach that varies field and aggression every over, to test the laws with calls
/// the computer coach would not make. Bowler choice stays with the computer coach.
class VaryingCoach extends Coach {
  final AiCoach ai = const AiCoach();
  int n = 0;
  @override
  BowlingCall bowling(Match match, Innings inn) =>
      BowlingCall(ai.chooseBowler(match, inn), FieldPreset.values[n++ % 3]);

  @override
  int batting(Match match, Innings inn) => 1 + (n++ % 5);
}

void main() {
  for (final fmt in ['T20I', 'ODI']) {
    final rules = formats[fmt]!;
    for (final pair in pairs) {
      group('$fmt ${pair[0]} v ${pair[1]}', () {
        for (var seed = 0; seed < 8; seed++) {
          test('laws hold, seed $seed', () {
            final m = play(fmt, pair[0], pair[1], seed, coachA: seed.isOdd ? VaryingCoach() : null);
            expect(m.finished, isTrue);
            expect(m.innings.length, 2);
            for (final inn in m.innings) {
              // overs: six legal balls each, except a last over cut short
              final byOver = <int, int>{};
              for (final e in inn.events.where((e) => e.legal)) {
                byOver[e.over] = (byOver[e.over] ?? 0) + 1;
              }
              final overs = byOver.keys.toList()..sort();
              for (final o in overs.take(overs.length - 1)) {
                expect(byOver[o], 6, reason: 'over $o');
              }
              expect(byOver[overs.last]! <= 6, isTrue);
              expect(inn.legalBalls <= rules.overs * 6, isTrue);
              // bowling: cap, and nobody bowls two overs in a row
              for (final v in inn.bowlerOvers.values) {
                expect(v <= rules.bowlerCap, isTrue);
              }
              final bowlerByOver = <int, String>{};
              for (final e in inn.events) {
                bowlerByOver[e.over] = e.bowler;
              }
              for (final o in overs.skip(1)) {
                expect(bowlerByOver[o] != bowlerByOver[o - 1], isTrue, reason: 'over $o');
              }
              // runs add up
              expect(inn.events.fold<int>(0, (a, e) => a + e.total), inn.runs);
              expect(inn.phaseRuns.values.fold<int>(0, (a, b) => a + b), inn.runs);
              expect(inn.events.where((e) => e.wicket.isNotEmpty).length, inn.wickets);
              // innings ends for a reason
              final allOut = inn.wickets >= 10;
              final fullOvers = inn.legalBalls == rules.overs * 6;
              final chased = inn.target != null && inn.runs >= inn.target!;
              expect(allOut || fullOvers || chased, isTrue);
              // free hit: no bowler wicket on a free-hit ball, and a no-ball makes the next legal ball free
              for (var i = 0; i < inn.events.length; i++) {
                final e = inn.events[i];
                if (e.freeHit) expect(['bowled', 'caught', 'lbw', 'stumped'].contains(e.wicket), isFalse);
                if (e.extraType == 'noball' && i + 1 < inn.events.length) {
                  expect(inn.events[i + 1].freeHit, isTrue);
                }
              }
            }
            // second innings chases the right target and the result matches the score
            final f = m.innings[0], s = m.innings[1];
            expect(s.target, f.runs + 1);
            if (s.runs >= s.target!) {
              expect(m.winner, s.batting);
            } else if (s.runs == f.runs) {
              expect(m.winner, isNull);
            } else {
              expect(m.winner, f.batting);
            }
          });
        }
      });
    }
  }

  test('same seed replays the same match', () {
    final a = play('T20I', 'India', 'Pakistan', 11).scorecard();
    final b = play('T20I', 'India', 'Pakistan', 11).scorecard();
    expect(a, b);
  });

  test('illegal calls are refused', () {
    final (s, model) = setup('T20I');
    final xi = pickXi(s.byNation['India']!, 6);
    final xj = pickXi(s.byNation['England']!, 6);
    final m = Match('T20I', 'India', xi, 'England', xj, model, seed: 3);
    final inn = m.current;
    final fielding = m.teams[inn.bowling]!;
    final batting = m.teams[inn.batting]!;
    final notInXi = batting.first;
    expect(() => m.playOver(call: BowlingCall(notInXi), aggression: 3), throwsArgumentError);
    final first = fielding.firstWhere((p) => p.bowls);
    m.playOver(call: BowlingCall(first), aggression: 3);
    if (m.current.number == 1) {
      expect(() => m.playOver(call: BowlingCall(first), aggression: 3), throwsArgumentError);
      final other = fielding.firstWhere((p) => p.bowls && p.id != first.id);
      expect(() => m.playOver(call: BowlingCall(other), aggression: 6), throwsArgumentError);
    }
  });

  test('tilt hits its target mean', () {
    final d = {0: 0.35, 1: 0.35, 2: 0.08, 3: 0.01, 4: 0.13, 6: 0.08};
    for (final t in [0.6, 1.0, 1.5, 2.5]) {
      final r = BallModel.tilt(d, t);
      var mean = 0.0;
      r.forEach((k, v) => mean += k * v);
      expect((mean - t).abs() < 1e-6, isTrue);
    }
  });

  test('every nation gets an XI with at least 5 bowlers', () {
    for (final fmt in formats.keys) {
      final (s, _) = setup(fmt);
      for (final n in nations) {
        final xi = pickXi(s.byNation[n]!, formats[fmt]!.wicketCost);
        expect(validateXi(xi, s.byNation[n]!), isNull, reason: '$fmt $n');
      }
    }
  });

  test('state keys', () {
    expect(stateKey(1, 'death', 0), '1|death|0-1');
    expect(stateKey(2, 'middle', 5), '2|middle|4-5');
    expect(stateKey(1, 'powerplay', 12), '1|powerplay|8-9');
  });

  test('validateXi catches bad teams', () {
    final (s, _) = setup('ODI');
    final squad = s.byNation['India']!;
    final xi = pickXi(squad, 12);
    expect(validateXi(xi.take(10).toList(), squad), isNotNull);
    expect(validateXi([...xi.take(10), xi.first], squad), isNotNull);
    final batters = squad.where((p) => !p.bowls).take(7).toList();
    if (batters.length == 7) {
      final weak = [...batters, ...squad.where((p) => p.bowls).take(4)];
      expect(validateXi(weak, squad), isNotNull);
    }
  });
}

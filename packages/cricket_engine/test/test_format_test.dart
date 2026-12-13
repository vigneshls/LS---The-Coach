import 'dart:convert';
import 'dart:io';

import 'package:cricket_engine/cricket_engine.dart';
import 'package:test/test.dart';

Map<String, dynamic> _json(String p) => jsonDecode(File(p).readAsStringSync()) as Map<String, dynamic>;

final _pack = _json('assets/player_pack.json');
final _base = _json('assets/base_rates.json');
final _cal = _json('assets/calibration.json');
final _squads = loadSquads('Test', _pack);
final _model = BallModel('Test', _squads.means, _base, _cal);

Match newTest(String a, String b, int seed, {Set<String>? manual}) {
  final w = formats['Test']!.wicketCost;
  return Match(
    'Test',
    a,
    pickXi(_squads.byNation[a]!, w),
    b,
    pickXi(_squads.byNation[b]!, w),
    _model,
    seed: seed,
    manual: manual,
  );
}

void main() {
  final rules = formats['Test']!;
  for (final pair in [
    ['India', 'Australia'],
    ['England', 'Zimbabwe'],
    ['South Africa', 'New Zealand'],
  ]) {
    for (var seed = 0; seed < 10; seed++) {
      test('Test laws hold: ${pair[0]} v ${pair[1]} seed $seed', () {
        final m = newTest(pair[0], pair[1], seed).playAll();
        expect(m.finished, isTrue);
        expect(m.innings.length, inInclusiveRange(2, 4));
        expect(m.matchBalls <= rules.matchOvers * 6, isTrue);
        for (final inn in m.innings) {
          expect(inn.events.fold<int>(0, (a, e) => a + e.total), inn.runs);
          expect(inn.events.where((e) => e.wicket.isNotEmpty).length, inn.wickets);
          for (var i = 1; i < inn.overBowlers.length; i++) {
            expect(inn.overBowlers[i] != inn.overBowlers[i - 1], isTrue);
          }
        }
        // each side bats at most twice, in a legal order
        expect(m.innings.where((i) => i.batting == m.teamA).length <= 2, isTrue);
        expect(m.innings.where((i) => i.batting == m.teamB).length <= 2, isTrue);
        expect(m.innings[1].batting, isNot(m.innings[0].batting));
        if (m.innings.length >= 3 && m.innings[2].batting == m.innings[1].batting) {
          expect(m.firstInningsLead >= rules.followOnMargin, isTrue, reason: 'follow-on needs a 200 lead');
        }
        // the result matches the scores
        final a = m.runsOf(m.teamA), b = m.runsOf(m.teamB);
        if (m.winner == m.teamA) expect(a > b, isTrue);
        if (m.winner == m.teamB) expect(b > a, isTrue);
        if (m.result.contains('innings')) expect(m.innings.length, 3);
        if (m.result == 'Match drawn') {
          final last = m.innings.last;
          expect(m.matchBallsLeft <= 0 || !m.allOut(last), isTrue);
        }
      });
    }
  }

  test('a human side can declare and decides the follow-on', () {
    final m = newTest('India', 'Zimbabwe', 4, manual: {'India', 'Zimbabwe'});
    while (m.current.number == 1 && m.current.runs < 100) {
      m.playOver();
    }
    if (m.current.number == 1) {
      final n = m.current.batting;
      expect(m.declare(), isNull);
      expect(m.innings[0].declared, isTrue);
      expect(m.current.number, 2);
      expect(m.current.batting, isNot(n));
    }
    // keep going; when a follow-on decision comes, the match waits for it
    var guard = 0;
    while (!m.finished && guard++ < 2000) {
      if (m.pendingFollowOn) {
        expect(() => m.playOver(), throwsStateError);
        m.decideFollowOn(true);
        expect(m.current.batting, m.innings[1].batting);
        continue;
      }
      m.playOver();
    }
    expect(m.finished, isTrue);
  });

  test('no declaring in limited overs', () {
    final s = loadSquads('ODI', _pack);
    final model = BallModel('ODI', s.means, _base, _cal);
    final m = Match(
      'ODI',
      'India',
      pickXi(s.byNation['India']!, 12),
      'England',
      pickXi(s.byNation['England']!, 12),
      model,
      seed: 1,
    );
    expect(m.declare(), isNotNull);
  });

  test('Test realism over many matches', () {
    final totals = <int, List<int>>{1: [], 2: [], 3: [], 4: []};
    var draws = 0, n = 0, overs = 0;
    const sides = [
      'India',
      'Australia',
      'England',
      'South Africa',
      'New Zealand',
      'Pakistan',
      'Sri Lanka',
      'West Indies',
    ];
    for (var seed = 0; seed < 120; seed++) {
      final a = sides[seed % sides.length], b = sides[(seed * 3 + 1) % sides.length];
      if (a == b) continue;
      final m = newTest(a, b, 1000 + seed).playAll();
      n++;
      overs += m.matchBalls ~/ 6;
      if (m.winner == null) draws++;
      for (final i in m.innings) {
        if (m.allOut(i) || i.declared) totals[i.number]!.add(i.runs);
      }
    }
    double mean(List<int> l) => l.isEmpty ? 0 : l.reduce((a, b) => a + b) / l.length;
    final line =
        'inn1 ${mean(totals[1]!).toStringAsFixed(0)} inn2 ${mean(totals[2]!).toStringAsFixed(0)} '
        'inn3 ${mean(totals[3]!).toStringAsFixed(0)} inn4 ${mean(totals[4]!).toStringAsFixed(0)} '
        'draws ${(100 * draws / n).toStringAsFixed(0)}% overs ${(overs / n).toStringAsFixed(0)}';
    // ignore: avoid_print
    print(line);
    // real Tests since 2021 (Cricsheet): 320, 311, 239, 203; 13% drawn; 295 overs a match
    expect(mean(totals[1]!), inInclusiveRange(240, 420));
    expect(draws / n, lessThan(0.45));
  });
}

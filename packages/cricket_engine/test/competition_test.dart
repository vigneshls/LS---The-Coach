import 'dart:convert';
import 'dart:io';

import 'package:cricket_engine/cricket_engine.dart';
import 'package:test/test.dart';

Map<String, dynamic> _json(String p) => jsonDecode(File(p).readAsStringSync()) as Map<String, dynamic>;

final _pack = _json('assets/player_pack.json');
final _base = _json('assets/base_rates.json');
final _cal = _json('assets/calibration.json');
final _setup = <String, (Squads, BallModel)>{};

Match make(String fmt, String a, String b, int seed) {
  final (s, m) = _setup.putIfAbsent(fmt, () {
    final s = loadSquads(fmt, _pack);
    return (s, BallModel(fmt, s.means, _base, _cal));
  });
  final w = formats[fmt]!.wicketCost;
  return Match(fmt, a, pickXi(s.byNation[a]!, w), b, pickXi(s.byNation[b]!, w), m, seed: seed);
}

/// Plays the whole competition, the player's matches by the computer coach too.
Competition playOut(Competition c) {
  var guard = 0;
  while (guard++ < 200) {
    final f = c.simulateToYourMatch(make);
    if (f == null) break;
    c.record(f, FixtureResult.of(make(c.format, f.a, f.b, f.seed).playAll()));
  }
  return c;
}

void main() {
  test('five tournaments with original names', () {
    expect(tournaments.map((t) => t.name), [
      'The Urn',
      'Desert Cup',
      'Asian Championship',
      'World 50-Over Cup',
      'World T20 Cup',
    ]);
  });

  for (final n in [1, 3, 5]) {
    test('bilateral $n-match T20 series plays out', () {
      final c = playOut(Competition.series('T20I', 'India', 'Australia', n, 7));
      expect(c.finished, isTrue);
      expect(c.fixtures.where((f) => f.played).length, n);
      expect(c.outcome, isNotNull);
    });
  }

  test('The Urn is five Tests', () {
    final d = tournamentById('urn')!;
    final c = Competition.tournament(d, 'Test', 'England', ['England', 'Australia'], 3);
    expect(c.fixtures.length, 5);
    playOut(c);
    expect(c.finished, isTrue);
    expect(c.outcome, anyOf(contains('win the series'), contains('Series drawn')));
  });

  for (final d in tournaments.where((t) => t.id != 'urn')) {
    test('${d.name} with default teams: league, knockouts, champion', () {
      final c = Competition.tournament(d, d.formatOptions.first, d.defaultTeams.first, d.defaultTeams, 11);
      final league = c.fixtures.where((f) => f.group.isNotEmpty).toList();
      // every pair in a group meets [rounds] times
      for (final g in c.groupNames) {
        final teams = c.table(g).map((r) => r.team).toList();
        final n = teams.length;
        expect(league.where((f) => f.group == g).length, d.rounds * n * (n - 1) ~/ 2);
      }
      playOut(c);
      expect(c.finished, isTrue);
      final fin = c.fixtures.firstWhere((f) => f.stage == 'Final');
      expect(fin.played, isTrue);
      expect(c.outcome, endsWith('win the ${d.name}'));
      // the table adds up
      for (final g in c.groupNames) {
        final t = c.table(g);
        expect(t.fold<int>(0, (a, r) => a + r.won), t.fold<int>(0, (a, r) => a + r.lost));
      }
    });
  }

  test('custom teams and save round trip', () {
    final d = tournamentById('worldT20')!;
    final teams = ['India', 'Ireland', 'Zimbabwe', 'England', 'Pakistan', 'Afghanistan', 'Sri Lanka', 'West Indies'];
    final c = Competition.tournament(d, 'T20I', 'Ireland', teams, 5);
    c.simulateToYourMatch(make);
    final copy = Competition.fromJson(jsonDecode(jsonEncode(c.toJson())) as Map<String, dynamic>);
    expect(jsonEncode(copy.toJson()), jsonEncode(c.toJson()));
    expect(copy.next?.id, c.next?.id);
  });

  test('wrong team counts are refused', () {
    final d = tournamentById('desert')!;
    expect(() => Competition.tournament(d, 'ODI', 'India', ['India', 'Pakistan'], 1), throwsArgumentError);
    expect(() => Competition.series('ODI', 'India', 'Pakistan', 6, 1), throwsArgumentError);
  });
}

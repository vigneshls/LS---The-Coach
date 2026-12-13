import 'dart:convert';
import 'dart:io';

import 'package:cricket_engine/cricket_engine.dart';
import 'package:test/test.dart';

Map<String, dynamic> _json(String p) => jsonDecode(File(p).readAsStringSync()) as Map<String, dynamic>;

final _pack = _json('assets/player_pack.json');
final _base = _json('assets/base_rates.json');
final _cal = _json('assets/calibration.json');
final _setup = <String, (Squads, BallModel)>{};

Match make(String fmt, int seed, {bool drs = true, Set<String>? manual}) {
  final (s, m) = _setup.putIfAbsent(fmt, () {
    final s = loadSquads(fmt, _pack);
    return (s, BallModel(fmt, s.means, _base, _cal));
  });
  final w = formats[fmt]!.wicketCost;
  return Match(
    fmt,
    'India',
    pickXi(s.byNation['India']!, w),
    'Australia',
    pickXi(s.byNation['Australia']!, w),
    m,
    seed: seed,
    drs: drs,
    manual: manual,
  );
}

/// Plays a match where India's coach is human and answers every review prompt with [answer].
(Match, List<Review>) playHuman(int seed, bool Function(Review) answer) {
  final m = make('T20I', seed, manual: {'India'});
  final asked = <Review>[];
  while (!m.finished) {
    m.playOver();
    while (m.pendingReview != null) {
      asked.add(m.pendingReview!);
      m.resolveReview(answer(m.pendingReview!));
    }
  }
  return (m, asked);
}

List<Review> reviews(Match m) => [
  for (final i in m.innings)
    for (final e in i.events)
      if (e.review != null) e.review!,
];

void main() {
  test('no appeals without DRS, so old results are unchanged', () {
    final m = make('T20I', 7, drs: false)..playAll();
    expect(reviews(m), isEmpty);
  });

  test('DRS matches replay the same', () {
    String sig(Match m) => m.innings.map((i) => i.events.map((e) => e.text).join('|')).join('#');
    expect(sig(make('ODI', 11)..playAll()), sig(make('ODI', 11)..playAll()));
  });

  test('appeals, umpire errors and reviews happen at sensible rates', () {
    final all = <Review>[];
    for (var s = 0; s < 40; s++) {
      all.addAll(reviews(make('T20I', s)..playAll()));
    }
    expect(all.length, greaterThan(40));
    expect(all.where((r) => r.umpireOut != r.trulyOut), isNotEmpty);
    expect(all.where((r) => r.overturned), isNotEmpty);
    expect(all.where((r) => r.umpiresCall && r.reviewed), isNotEmpty);
    expect(all.every((r) => r.resolved), isTrue);
  });

  test('unsuccessful reviews are capped per side per innings', () {
    for (var s = 0; s < 30; s++) {
      final m = make('T20I', s)..playAll();
      for (final inn in m.innings) {
        for (final lost in inn.reviewsLost.values) {
          expect(lost, lessThanOrEqualTo(2));
        }
      }
    }
    final t = make('Test', 3)..playAll();
    for (final inn in t.innings) {
      for (final lost in inn.reviewsLost.values) {
        expect(lost, lessThanOrEqualTo(3));
      }
    }
  });

  test('the human coach decides reviews and the truth decides the outcome', () {
    final (m, asked) = playHuman(5, (_) => true);
    expect(m.finished, isTrue);
    for (final r in asked) {
      expect(r.reviewed, isTrue);
      expect(r.challenger, 'India');
      if (!r.umpiresCall) expect(r.finalOut, r.trulyOut);
    }
    final (m2, asked2) = playHuman(5, (_) => false);
    expect(m2.finished, isTrue);
    for (final r in asked2) {
      expect(r.reviewed, isFalse);
      expect(r.finalOut, r.umpireOut);
    }
  });

  test('a review prompt only comes when India has reviews left', () {
    for (var s = 0; s < 15; s++) {
      final m = make('T20I', s, manual: {'India'});
      while (!m.finished) {
        m.playOver();
        while (m.pendingReview != null) {
          expect(m.reviewsLeft(m.current, 'India'), greaterThan(0));
          expect(() => m.playOver(), throwsStateError);
          m.resolveReview(true);
        }
      }
    }
  });
}

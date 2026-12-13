import 'dart:ui' show Color, Offset, Size;

import 'package:cricket_coach/view/field_painter.dart';
import 'package:cricket_coach/view/scene.dart';
import 'package:cricket_engine/cricket_engine.dart';
import 'package:flutter_test/flutter_test.dart';

BallEvent ev(int ball, {int runs = 0, String wicket = '', String extra = '', int extras = 0}) {
  final e = BallEvent(1, 16, ball, 'Bowler', 'Batter', false)
    ..runsBatter = runs
    ..wicket = wicket
    ..extraType = extra
    ..extras = extras
    ..text = 'ball $ball';
  return e;
}

void main() {
  final over = [
    ev(1, runs: 1),
    ev(2),
    ev(3, runs: 4),
    ev(4, wicket: 'bowled'),
    ev(5, runs: 6),
    ev(6, extra: 'wide', extras: 1),
    ev(7, wicket: 'caught'),
    ev(8, runs: 2),
  ];

  test('each ball gets the right shot, chip and label', () {
    final plans = [for (final e in over) planBall(e, FieldPreset.balanced)];
    expect(plans.map((p) => p.shot), [
      Shot.run,
      Shot.dot,
      Shot.four,
      Shot.bowled,
      Shot.six,
      Shot.wide,
      Shot.caught,
      Shot.run,
    ]);
    expect(plans.map((p) => p.chip), ['1', '•', '4', 'W', '6', 'Wd', 'W', '2']);
    expect(plans[2].label, 'FOUR!');
    expect(plans[3].label, 'BOWLED!');
    expect(plans[6].label, 'CAUGHT!');
    expect(plans[5].label, 'WIDE');
  });

  test('shots land on the field and boundaries reach the rope', () {
    for (var o = 0; o < 20; o++) {
      for (var b = 1; b <= 6; b++) {
        for (final r in [1, 2, 4, 6]) {
          final e = BallEvent(1, o, b, 'x', 'y', false)..runsBatter = r;
          final p = planBall(e, FieldPreset.attacking);
          final d = Offset(p.tx - 180, p.ty - 180).distance;
          if (r == 4) expect(d, closeTo(171, 0.01));
          if (r == 6) expect(d, closeTo(176, 0.01));
          if (r < 4) expect(d, lessThanOrEqualTo(160.01));
        }
      }
    }
  });

  test('frames count balls shown and keep every figure on screen', () {
    final plans = [for (final e in over) planBall(e, FieldPreset.balanced)];
    const kit = Kit(Color(0xFF000000), Color(0xFF000000), Color(0xFF000000));
    for (var t = 0.0; t < overSeconds(plans) + 1; t += 0.1) {
      final f = frameAt(
        plans,
        t,
        fieldSpots[FieldPreset.attacking]!,
        fieldSpots[FieldPreset.defensive]!,
        t / 2,
        kit,
        kit,
        'idle',
      );
      expect(f.figures.length, 14);
      expect(f.ballsDone, lessThanOrEqualTo(plans.length));
      // in the 2D view the batters, bowler and the ball while in play are always on screen
      final v = View2D.of(f, const Size(392, 520));
      for (final q in f.figures.where((q) => q.wy >= 128 && q.wy <= 240 && (q.wx - 182).abs() < 12)) {
        final s = v.at(q.wx, q.wy);
        expect(s.dx, inInclusiveRange(0, 392));
        expect(s.dy, inInclusiveRange(0, 520));
      }
      if (f.ballOn) {
        final b = v.at(f.ball.$1, f.ball.$2);
        expect(b.dx, inInclusiveRange(-4, 396), reason: 't=$t');
        expect(b.dy, inInclusiveRange(-4, 524), reason: 't=$t');
      }
    }
    final end = frameAt(
      plans,
      overSeconds(plans) + 1,
      fieldSpots[FieldPreset.balanced]!,
      fieldSpots[FieldPreset.balanced]!,
      1,
      kit,
      kit,
      'idle',
    );
    expect(end.ballsDone, plans.length);
    expect(end.commentary, 'idle');
  });
}

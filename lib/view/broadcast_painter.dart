import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'scene.dart';

/// A TV-style camera high behind the bowler's arm, looking down the pitch at the striker.
/// After a hit it rises and swings to follow the ball (driven by [Frame.zoom] and [Frame.focus]).
/// World units are the same as the top view: about 0.29 m each, z is height.
class BroadcastCam {
  final (double, double, double) eye;
  final (double, double, double) f, r, u; // forward, right, up (unit vectors)
  final double focal;
  final Size size;
  BroadcastCam._(this.eye, this.f, this.r, this.u, this.focal, this.size);

  static const _eye = (181.0, 28.0, 78.0), _look = (182.0, 196.0, 0.0);
  static const _highEye = (180.0, -30.0, 190.0);

  factory BroadcastCam.of(Frame fr, Size size) {
    final k = ((1 - fr.zoom) / 0.45).clamp(0.0, 1.0);
    final e = k == 0 ? _eye : _lerp3(_eye, _highEye, _smooth(k));
    final focus = (fr.focus.$1, fr.focus.$2, fr.focus.$3 * 0.4);
    final t = k == 0 ? _look : _lerp3(_look, focus, _smooth(math.min(1, k * 1.4)));
    final f = _norm(_sub(t, e));
    final r = _norm(_cross(f, (0, 0, 1)));
    final u = _cross(r, f);
    final focal = size.height * (1.55 - 0.6 * k);
    return BroadcastCam._(e, f, r, u, focal, size);
  }

  /// Depth of a world point in front of the camera (negative: behind it).
  double depth((double, double, double) p) => _dot(_sub(p, eye), f);

  Offset at(double x, double y, [double z = 0]) {
    final d = _sub((x, y, z), eye);
    final zc = math.max(0.5, _dot(d, f));
    return Offset(size.width / 2 + _dot(d, r) / zc * focal, size.height * 0.46 - _dot(d, u) / zc * focal);
  }

  /// Screen size of [w] world units at a point.
  double scaleAt(double x, double y, [double z = 0]) => focal / math.max(0.5, depth((x, y, z)));

  /// A ground polygon, clipped in front of the camera, projected to the screen.
  Path poly(List<(double, double)> pts, {double z = 0}) => poly3([for (final q in pts) (q.$1, q.$2, z)]);

  /// Any flat polygon in the world (such as a slice of the stands), clipped and projected.
  Path poly3(List<(double, double, double)> pts) {
    const near = 4.0;
    final inP = <(double, double, double)>[];
    for (var i = 0; i < pts.length; i++) {
      final a = pts[i], b = pts[(i + 1) % pts.length];
      final da = depth(a) - near, db = depth(b) - near;
      if (da >= 0) inP.add(a);
      if ((da >= 0) != (db >= 0)) {
        final s = da / (da - db);
        inP.add(_lerp3(a, b, s));
      }
    }
    final path = Path();
    for (var i = 0; i < inP.length; i++) {
      final o = at(inP[i].$1, inP[i].$2, inP[i].$3);
      i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
    }
    return path..close();
  }

  static List<(double, double)> circle(double cx, double cy, double rad, [int n = 96]) => [
    for (var i = 0; i < n; i++) (cx + rad * math.cos(2 * math.pi * i / n), cy + rad * math.sin(2 * math.pi * i / n)),
  ];
}

double _smooth(double k) => k * k * (3 - 2 * k);
(double, double, double) _lerp3((double, double, double) a, (double, double, double) b, double s) =>
    (a.$1 + (b.$1 - a.$1) * s, a.$2 + (b.$2 - a.$2) * s, a.$3 + (b.$3 - a.$3) * s);
(double, double, double) _sub((double, double, double) a, (double, double, double) b) =>
    (a.$1 - b.$1, a.$2 - b.$2, a.$3 - b.$3);
double _dot((double, double, double) a, (double, double, double) b) => a.$1 * b.$1 + a.$2 * b.$2 + a.$3 * b.$3;
(double, double, double) _cross((double, double, double) a, (double, double, double) b) =>
    (a.$2 * b.$3 - a.$3 * b.$2, a.$3 * b.$1 - a.$1 * b.$3, a.$1 * b.$2 - a.$2 * b.$1);
(double, double, double) _norm((double, double, double) a) {
  final l = math.sqrt(_dot(a, a));
  return (a.$1 / l, a.$2 / l, a.$3 / l);
}

/// Paints the broadcast view: stands, striped outfield, pitch, stumps, players as small figures
/// in team kit, and the ball with its shadow.
class BroadcastPainter extends CustomPainter {
  BroadcastPainter(this.frame, {this.redBall = false});
  final Frame frame;
  final bool redBall;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final cam = BroadcastCam.of(frame, size);

    // sky
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF5FA4E0), Color(0xFFCDE6F7)],
        ).createShader(Offset.zero & size),
    );
    // stands: a raked bowl from the boards up to a roof line, drawn far side first
    const n = 72, r0 = 194.0, r1 = 268.0, z0 = 3.0, z1 = 62.0;
    (double, double, double) ring(double rad, double z, int i) =>
        (180 + rad * math.cos(2 * math.pi * i / n), 180 + rad * math.sin(2 * math.pi * i / n), z);
    final slices = [for (var i = 0; i < n; i++) i]
      ..sort((a, b) => cam.depth(ring(r0, z0, b)).compareTo(cam.depth(ring(r0, z0, a))));
    final standPaint = Paint();
    const crowdColours = [
      Color(0xFFE5E7EB),
      Color(0xFF60A5FA),
      Color(0xFFF59E0B),
      Color(0xFFF87171),
      Color(0xFF34D399),
    ];
    for (final i in slices) {
      // roof
      standPaint.color = const Color(0xFF1F2A40);
      canvas.drawPath(
        cam.poly3([ring(r1, z1, i), ring(r1, z1, i + 1), ring(r1 + 6, z1 + 10, i + 1), ring(r1 + 6, z1 + 10, i)]),
        standPaint,
      );
      // seating
      standPaint.color = i.isEven ? const Color(0xFF3A4A69) : const Color(0xFF34435F);
      canvas.drawPath(
        cam.poly3([ring(r0, z0, i), ring(r0, z0, i + 1), ring(r1, z1, i + 1), ring(r1, z1, i)]),
        standPaint,
      );
      // crowd on this slice
      final local = math.Random(1000 + i);
      for (var j = 0; j < 26; j++) {
        final a = (i + local.nextDouble()) * 2 * math.pi / n, s = local.nextDouble();
        final rad = r0 + (r1 - r0) * s, z = z0 + (z1 - z0) * s + 1.2;
        final x = 180 + rad * math.cos(a), y = 180 + rad * math.sin(a);
        if (cam.depth((x, y, z)) < 6) continue;
        final o = cam.at(x, y, z);
        standPaint.color = crowdColours[(i * 7 + j) % crowdColours.length].withValues(alpha: 0.85);
        canvas.drawCircle(o, math.max(0.7, cam.scaleAt(x, y, z) * 1.3), standPaint);
      }
    }
    // boards
    canvas.drawPath(cam.poly(BroadcastCam.circle(180, 180, 192)), Paint()..color = const Color(0xFF0E1A33));
    canvas.drawPath(cam.poly(BroadcastCam.circle(180, 180, 189)), Paint()..color = const Color(0xFF2F8A3E));

    // outfield with mowing stripes
    final field = cam.poly(BroadcastCam.circle(180, 180, 186));
    canvas.save();
    canvas.clipPath(field);
    canvas.drawPath(field, Paint()..color = const Color(0xFF3E9B47));
    final stripe = Paint()..color = const Color(0xFF47A951);
    for (var y = -10.0; y < 380; y += 32) {
      canvas.drawPath(cam.poly([(-10, y), (370, y), (370, y + 16), (-10, y + 16)]), stripe);
    }
    canvas.restore();

    // rope and 30-yard circle
    canvas.drawPath(
      cam.poly(BroadcastCam.circle(180, 180, 171, 140)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = Colors.white,
    );
    final dash = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0x99FFFFFF);
    final c30 = BroadcastCam.circle(180, 180, 92, 80);
    for (var i = 0; i < c30.length; i += 2) {
      final a = c30[i], b = c30[(i + 1) % c30.length];
      if (cam.depth((a.$1, a.$2, 0)) < 5 || cam.depth((b.$1, b.$2, 0)) < 5) continue;
      canvas.drawLine(cam.at(a.$1, a.$2), cam.at(b.$1, b.$2), dash);
    }

    // pitch and creases
    canvas.drawPath(
      cam.poly([(175.5, 139), (184.5, 139), (184.5, 221), (175.5, 221)]),
      Paint()..color = const Color(0xFFD9C38E),
    );
    canvas.drawPath(
      cam.poly([(177, 147), (183, 147), (183, 213), (177, 213)]),
      Paint()..color = const Color(0xFFE3CF9E),
    );
    final crease = Paint()
      ..color = Colors.white
      ..strokeWidth = 1.2;
    for (final y in [149.0, 211.0]) {
      canvas.drawLine(cam.at(175.5, y), cam.at(184.5, y), crease);
    }
    for (final y in [145.0, 215.0]) {
      canvas.drawLine(cam.at(177.4, y), cam.at(182.6, y), crease);
    }

    // everything that stands up, far to near
    final items = <(double, void Function())>[];
    items.add((cam.depth((180, 145, 0)), () => _stumps(canvas, cam, 145, 0)));
    items.add((cam.depth((180, 215, 0)), () => _stumps(canvas, cam, 215, frame.stumpsTilt)));
    for (final q in frame.figures) {
      items.add((cam.depth((q.wx, q.wy, 0)), () => _figure(canvas, cam, q)));
    }
    if (frame.ballOn) {
      final b = frame.ball;
      items.add((cam.depth((b.$1, b.$2, b.$3 * 0.6)) - 0.5, () => _ball(canvas, cam)));
    }
    items.sort((a, b) => b.$1.compareTo(a.$1));
    for (final it in items) {
      if (it.$1 > 3) it.$2();
    }
  }

  void _stumps(Canvas canvas, BroadcastCam cam, double y, double tilt) {
    final broken = tilt / 30;
    final wood = Paint()
      ..color = const Color(0xFFF5E6C8)
      ..strokeCap = StrokeCap.round;
    for (var j = -1; j <= 1; j++) {
      final x = 180 + j * 1.3;
      final top = (x + j * 2.5 * broken, y + 2.2 * broken, 2.5 - 0.6 * broken);
      wood.strokeWidth = math.max(1, cam.scaleAt(x, y) * 0.45);
      canvas.drawLine(cam.at(x, y), cam.at(top.$1, top.$2, top.$3), wood);
    }
    final bail = Paint()
      ..color = const Color(0xFFF2C230)
      ..strokeWidth = math.max(1, cam.scaleAt(180, y) * 0.35);
    if (broken == 0) {
      canvas.drawLine(cam.at(178.6, y, 2.55), cam.at(181.4, y, 2.55), bail);
    } else {
      canvas.drawLine(
        cam.at(177 - 3 * broken, y + 6 * broken, 1 + 3 * broken),
        cam.at(178.4 - 3 * broken, y + 6.5 * broken, 1.2 + 3 * broken),
        bail,
      );
      canvas.drawLine(
        cam.at(182 + 3 * broken, y + 7 * broken, 1.5 + 2 * broken),
        cam.at(183.4 + 3 * broken, y + 7.2 * broken, 1.4 + 2 * broken),
        bail,
      );
    }
  }

  void _figure(Canvas canvas, BroadcastCam cam, Figure q) {
    final x = q.wx, y = q.wy;
    final s = cam.scaleAt(x, y);
    if (s < 0.05) return;
    final kit = q.kit;
    final foot = cam.at(x, y);
    final hip = cam.at(x, y, 3.0);
    final neck = cam.at(x, y, 5.3);
    final head = cam.at(x, y, 6.1);
    final w = math.max(1.2, s * 1.5);
    // shadow
    canvas.drawOval(
      Rect.fromCenter(center: foot, width: w * 2.6, height: w * 0.9),
      Paint()..color = const Color(0x44000000),
    );
    // legs
    final run = q.role == Role.striker || q.role == Role.nonStriker ? math.sin(frame.runPhase * math.pi * 2) : 0.0;
    final legs = Paint()
      ..color = q.role == Role.umpire ? kit.pants : kit.pants
      ..strokeWidth = math.max(1, w * 0.55)
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(hip, foot + Offset(-w * 0.35 + run * w * 0.4, 0), legs);
    canvas.drawLine(hip, foot + Offset(w * 0.35 - run * w * 0.4, 0), legs);
    // body
    final body = Paint()
      ..color = kit.shirt
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(hip, neck, body);
    // arms: the bowler's arm windmills, the striker holds the bat
    final arm = Paint()
      ..color = kit.shirt
      ..strokeWidth = math.max(0.8, w * 0.38)
      ..strokeCap = StrokeCap.round;
    final shoulder = cam.at(x, y, 5.0);
    if (q.role == Role.bowler && frame.armAngle > 0 && frame.armAngle < 360) {
      final a = frame.armAngle * math.pi / 180;
      canvas.drawLine(shoulder, cam.at(x + 2.6 * math.sin(a), y, 5.0 + 2.6 * math.cos(a)), arm);
    } else {
      canvas.drawLine(shoulder, cam.at(x - 1.2, y, 3.4), arm);
      canvas.drawLine(shoulder, cam.at(x + 1.2, y, 3.4), arm);
    }
    if (q.role == Role.striker || q.role == Role.nonStriker) {
      final a = (q.role == Role.striker ? frame.batAngle : 160) * math.pi / 180;
      final hands = (x - 0.4, y, 3.6);
      final tip = (x - 0.4 - 3.6 * math.sin(a) * 0.6, y - 1.2 * math.cos(a), 3.6 - 3.4 * math.cos(a));
      canvas.drawLine(
        cam.at(hands.$1, hands.$2, hands.$3),
        cam.at(tip.$1, tip.$2, tip.$3),
        Paint()
          ..color = const Color(0xFFE8C887)
          ..strokeWidth = math.max(1, w * 0.55)
          ..strokeCap = StrokeCap.round,
      );
    }
    // head: helmet or cap in the cap colour (umpires in a white hat)
    canvas.drawCircle(head, math.max(1, w * 0.62), Paint()..color = q.role == Role.umpire ? Colors.white : kit.cap);
    if (q.role == Role.keeper) {
      // gloves
      canvas.drawCircle(cam.at(x - 0.8, y, 3.2), math.max(0.8, w * 0.35), Paint()..color = Colors.white);
      canvas.drawCircle(cam.at(x + 0.8, y, 3.2), math.max(0.8, w * 0.35), Paint()..color = Colors.white);
    }
  }

  void _ball(Canvas canvas, BroadcastCam cam) {
    final (x, y, h) = frame.ball;
    final z = h * 0.6;
    final r = math.max(3.2, cam.scaleAt(x, y, z) * 0.55);
    canvas.drawOval(
      Rect.fromCenter(center: cam.at(x, y), width: r * 2.2, height: r * 0.9),
      Paint()..color = const Color(0x55000000),
    );
    final colour = redBall ? const Color(0xFFD62828) : Colors.white;
    final tr = frame.trail;
    if (tr != null) {
      canvas.drawLine(
        cam.at(tr.$1, tr.$2, tr.$3 * 0.6),
        cam.at(x, y, z),
        Paint()
          ..strokeWidth = r * 1.2
          ..strokeCap = StrokeCap.round
          ..color = colour.withValues(alpha: 0.35),
      );
    }
    final o = cam.at(x, y, z);
    if (z > 2) {
      // a soft halo so the ball can be followed against the crowd
      canvas.drawCircle(o, r * 2.6, Paint()..color = const Color(0x44FFF7D6));
    }
    canvas.drawCircle(o, r, Paint()..color = colour);
    canvas.drawCircle(
      o,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.6
        ..color = const Color(0x66000000),
    );
  }

  @override
  bool shouldRepaint(BroadcastPainter old) => !identical(old.frame, frame) || old.redBall != redBall;
}

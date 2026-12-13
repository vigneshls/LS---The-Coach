import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'scene.dart';

/// Where the 2D view looks: a close view of the pitch while the ball is bowled, pulling back to the
/// whole ground for a big hit. Maps world units to the widget.
class View2D {
  final Offset centre;
  final double scale;
  final Size size;
  const View2D(this.centre, this.scale, this.size);

  /// Close view shows about 210 world units across; the whole ground is 380.
  static const double near = 210, far = 380;

  factory View2D.of(Frame f, Size size) {
    final want = (near / f.zoom).clamp(near, far);
    // fit the wanted width, but never show less height than 0.9 of it
    final scale = math.min(size.width / want, size.height / (want * 0.9));
    final t = (want - near) / (far - near);
    final base = const Offset(180, 184);
    final follow = Offset(f.focus.$1 - strikerX, f.focus.$2 - strikerY);
    var c = Offset.lerp(base + follow, const Offset(180, 180), t * 0.55)!;
    // keep the view on the ground
    final hw = size.width / scale / 2, hh = size.height / scale / 2;
    c = Offset(
      c.dx.clamp(180 - math.max(0, 185 - hw), 180 + math.max(0, 185 - hw)),
      c.dy.clamp(180 - math.max(0, 185 - hh), 180 + math.max(0, 185 - hh)),
    );
    return View2D(c, scale, size);
  }

  Offset at(double wx, double wy) =>
      Offset(size.width / 2 + (wx - centre.dx) * scale, size.height / 2 + (wy - centre.dy) * scale);
}

/// Paints the ground from above, with every player as a dot in team colours.
class FieldPainter extends CustomPainter {
  FieldPainter(this.frame, {this.redBall = false});
  final Frame frame;

  /// Tests use a red ball, limited-overs a white one.
  final bool redBall;

  static final _shadow = Paint()..color = const Color(0x40000000);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final v = View2D.of(frame, size);
    final k = v.scale;
    Offset at(double x, double y) => v.at(x, y);

    // outside the rope, the boards and stands are a plain dark ring
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF16351F));
    final c = at(180, 180);
    canvas.drawCircle(c, 186 * k, Paint()..color = const Color(0xFF1E4A2A));
    // grass with mowing stripes
    canvas.save();
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: c, radius: 176 * k)));
    canvas.drawCircle(c, 176 * k, Paint()..color = const Color(0xFF3E9B47));
    final stripe = Paint()..color = const Color(0xFF46A84F);
    for (var y = 4.0; y < 360; y += 32) {
      canvas.drawRect(Rect.fromPoints(at(0, y), at(360, y + 16)), stripe);
    }
    canvas.restore();
    // rope and the 30-yard circle
    canvas.drawCircle(
      c,
      171 * k,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.5, 1.4 * k)
        ..color = Colors.white,
    );
    final dash = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1, 0.9 * k)
      ..color = const Color(0xAAFFFFFF);
    for (var a = 0.0; a < 2 * math.pi; a += 2 * math.pi / 60) {
      canvas.drawArc(Rect.fromCircle(center: c, radius: 92 * k), a, math.pi / 90, false, dash);
    }
    // pitch, creases and stumps
    canvas.drawRect(Rect.fromPoints(at(175.5, 139), at(184.5, 221)), Paint()..color = const Color(0xFFD9C38E));
    canvas.drawRect(Rect.fromPoints(at(177, 147), at(183, 213)), Paint()..color = const Color(0xFFE3CF9E));
    final crease = Paint()
      ..color = Colors.white
      ..strokeWidth = math.max(1, 0.5 * k);
    for (final y in [149.0, 211.0]) {
      canvas.drawLine(at(175.5, y), at(184.5, y), crease);
    }
    for (final y in [145.0, 215.0]) {
      canvas.drawLine(at(177.4, y), at(182.6, y), crease);
    }
    _stumps(canvas, at, 145, 0, k);
    _stumps(canvas, at, 215, frame.stumpsTilt, k);

    final r = (4.0 * k).clamp(5.0, 10.0);
    for (final q in frame.figures.reversed) {
      _player(canvas, at(q.wx, q.wy), q, r);
    }
    _ball(canvas, at, k);
  }

  void _stumps(Canvas canvas, Offset Function(double, double) at, double y, double tilt, double k) {
    final wood = Paint()..color = const Color(0xFFF5E6C8);
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = const Color(0xFF6B4E2E);
    final s = math.max(1.4, 0.55 * k);
    final broken = tilt / 30; // 0 standing, 1 scattered
    for (var j = -1; j <= 1; j++) {
      final p = at(180 + j * 1.3 + j * 2.2 * broken, y + 2.6 * broken * (j == 0 ? 1.4 : 0.8));
      canvas.drawCircle(p, s, wood);
      canvas.drawCircle(p, s, edge);
    }
    if (broken > 0) {
      // the bails fly back towards the keeper
      final bail = Paint()
        ..color = const Color(0xFFF5E6C8)
        ..strokeWidth = math.max(1.2, 0.5 * k)
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(at(177.5 - 2 * broken, y + 6 * broken), at(179 - 2 * broken, y + 7 * broken), bail);
      canvas.drawLine(at(181 + 3 * broken, y + 8 * broken), at(182.5 + 3 * broken, y + 7.2 * broken), bail);
    }
  }

  void _player(Canvas canvas, Offset p, Figure q, double r) {
    final kit = q.kit;
    final rr = q.role == Role.striker || q.role == Role.nonStriker ? r * 1.1 : r;
    canvas.drawCircle(p.translate(r * 0.18, r * 0.28), rr, _shadow);
    if (q.role == Role.striker || q.role == Role.nonStriker) {
      // the bat: points the way the striker swings it
      final a = (q.role == Role.striker ? -frame.batAngle : 160) * math.pi / 180;
      final dir = Offset(math.sin(a), -math.cos(a));
      final bat = Paint()
        ..color = const Color(0xFFE8C887)
        ..strokeWidth = r * 0.55
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(p + dir * (rr * 0.8), p + dir * (rr * 2.3), bat);
    }
    canvas.drawCircle(p, rr, Paint()..color = kit.shirt);
    canvas.drawCircle(p, rr * 0.45, Paint()..color = q.role == Role.umpire ? const Color(0xFF111827) : kit.cap);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = q.role == Role.bowler && frame.armAngle > 0 && frame.armAngle < 360 ? 2.6 : 1.4
      ..color = q.role == Role.bowler && frame.armAngle > 0 && frame.armAngle < 360
          ? const Color(0xFFFFE27A)
          : (q.role == Role.keeper ? kit.pants : Colors.white);
    canvas.drawCircle(p, rr, ring);
  }

  void _ball(Canvas canvas, Offset Function(double, double) at, double k) {
    if (!frame.ballOn) return;
    final (x, y, h) = frame.ball;
    final ground = at(x, y);
    final lift = Offset(0, -h * k * 0.55);
    final r = math.max(2.6, 1.15 * k) * (1 + h / 90);
    canvas.drawOval(Rect.fromCenter(center: ground, width: r * 2.2, height: r * 1.3), _shadow);
    final colour = redBall ? const Color(0xFFD62828) : Colors.white;
    final tr = frame.trail;
    if (tr != null) {
      canvas.drawLine(
        at(tr.$1, tr.$2) + Offset(0, -tr.$3 * k * 0.55),
        ground + lift,
        Paint()
          ..strokeWidth = r * 1.1
          ..strokeCap = StrokeCap.round
          ..color = colour.withValues(alpha: 0.35),
      );
    }
    canvas.drawCircle(ground + lift, r, Paint()..color = colour);
    canvas.drawCircle(
      ground + lift,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = const Color(0x66000000),
    );
  }

  @override
  bool shouldRepaint(FieldPainter old) => !identical(old.frame, frame) || old.redBall != redBall;
}

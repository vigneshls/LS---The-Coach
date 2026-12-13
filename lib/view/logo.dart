import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// The game's emblem, the bat monogram: on a blue app tile, a cricket bat forms the "L", a white
/// "S" stands beside it, and a red ball flies off having just been hit. Under it, a plate reads
/// LS THE COACH. Original artwork, drawn in code so it stays sharp at any size; the only font is
/// Roboto, which ships with Flutter.
class LsLogo extends StatelessWidget {
  const LsLogo({super.key, this.size = 200, this.wordmark = true});

  /// Width of the tile.
  final double size;

  /// Shows the LS THE COACH plate under the tile.
  final bool wordmark;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(size, size * (wordmark ? 1.2 : 1)),
    painter: LogoPainter(wordmark: wordmark),
  );
}

/// Paints into a 200 x 240 design box (the 200 x 200 tile, the plate under it), or 200 x 200
/// without the plate.
class LogoPainter extends CustomPainter {
  LogoPainter({this.wordmark = true});
  final bool wordmark;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 200);
    _batMonogram(canvas);
    if (wordmark) _wordmark(canvas);
    canvas.restore();
  }

  @override
  bool shouldRepaint(LogoPainter old) => old.wordmark != wordmark;

  // ---------------------------------------------------------------- shared helpers

  static void _text(
    Canvas c,
    String s,
    Offset centre,
    double size,
    Color color, {
    FontWeight weight = FontWeight.w900,
    bool italic = false,
    double spacing = 0,
    List<Shadow>? shadows,
    Paint? foreground,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(
          fontFamily: 'Roboto',
          fontSize: size,
          fontWeight: weight,
          fontStyle: italic ? FontStyle.italic : FontStyle.normal,
          letterSpacing: spacing,
          color: foreground == null ? color : null,
          foreground: foreground,
          shadows: shadows,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, centre - Offset(tp.width / 2, tp.height / 2));
  }

  static void _shadow(Canvas c, Path p, {double dy = 4, double blur = 5, int alpha = 0x55}) {
    c.drawPath(
      p.shift(Offset(0, dy)),
      Paint()
        ..color = Color(alpha << 24)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur),
    );
  }

  static const _accent = Color(0xFFFF7A1A);

  /// "LS THE COACH" on a plate under the badge.
  void _wordmark(Canvas c) {
    final plate = RRect.fromRectAndRadius(const Rect.fromLTWH(14, 204, 172, 32), const Radius.circular(16));
    _shadow(c, Path()..addRRect(plate), dy: 2, blur: 3, alpha: 0x44);
    c.drawRRect(plate, Paint()..color = const Color(0xFF0B1426));
    c.drawRRect(
      plate,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = _accent,
    );
    _text(c, 'LS', const Offset(46, 220.5), 18, _accent, italic: true);
    _text(c, 'THE COACH', const Offset(118, 220.5), 15, Colors.white, weight: FontWeight.w800, spacing: 2.5);
  }

  // ---------------------------------------------------------------- C: the bat is the L

  void _batMonogram(Canvas c) {
    final tile = RRect.fromRectAndRadius(const Rect.fromLTWH(6, 6, 188, 188), const Radius.circular(44));
    _shadow(c, Path()..addRRect(tile));
    c.drawRRect(
      tile,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1749B8), Color(0xFF0A1C4A)],
        ).createShader(tile.outerRect),
    );
    // a light arc, like stadium floodlights
    c.drawArc(
      const Rect.fromLTWH(-40, -60, 280, 200),
      0.15 * math.pi,
      0.7 * math.pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 18
        ..color = const Color(0x1AFFFFFF),
    );
    c.save();
    c.translate(0, 4);
    c.skew(-0.18, 0); // the whole monogram leans forward
    c.translate(20, 0);
    // the bat: handle with grip bands, shoulders, blade, forming the upright of the L
    final handle = RRect.fromRectAndRadius(const Rect.fromLTWH(56, 30, 12, 34), const Radius.circular(5));
    c.drawRRect(handle, Paint()..color = const Color(0xFF111827));
    for (var y = 34.0; y < 62; y += 6) {
      c.drawLine(
        Offset(57, y),
        Offset(67, y + 2),
        Paint()
          ..strokeWidth = 2
          ..color = const Color(0xFFFF7A1A),
      );
    }
    final blade = Path()
      ..moveTo(50, 64)
      ..quadraticBezierTo(62, 58, 74, 64)
      ..lineTo(76, 140)
      ..quadraticBezierTo(62, 150, 48, 140)
      ..close();
    c.drawPath(
      blade,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFFFF4DD), Color(0xFFE9C98E)],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ).createShader(const Rect.fromLTWH(48, 60, 30, 90)),
    );
    // the foot of the L
    final foot = RRect.fromRectAndRadius(const Rect.fromLTWH(46, 142, 66, 16), const Radius.circular(4));
    c.drawRRect(foot, Paint()..color = const Color(0xFFFF7A1A));
    // the S
    _text(
      c,
      'S',
      const Offset(122, 104),
      104,
      Colors.white,
      spacing: 0,
      shadows: const [Shadow(color: Color(0x66000000), offset: Offset(2, 3), blurRadius: 3)],
    );
    c.restore();
    // the ball, just hit, with speed lines
    const ball = Offset(160, 44);
    for (var k = 0; k < 3; k++) {
      c.drawLine(
        Offset(118 - k * 4.0, 50 + k * 7.0),
        Offset(146 - k * 2.0, 46 + k * 4.0),
        Paint()
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..color = Color(0x88FFFFFF - k * 0x22000000),
      );
    }
    c.drawCircle(ball, 13, Paint()..color = const Color(0xFFD7193A));
    c.drawArc(
      Rect.fromCircle(center: ball, radius: 9),
      -0.9,
      1.8,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = Colors.white,
    );
  }
}

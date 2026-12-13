import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// The game's own emblem: a navy shield with a gold rim. The "L" is three stumps with bails and
/// a foot; the "S" is gold; a red ball with its seam sits on the shoulder. Under it, a gold band
/// reads THE COACH. Drawn in code so it stays sharp at any size and needs no font licence beyond
/// Roboto, which ships with Flutter.
class LsLogo extends StatelessWidget {
  const LsLogo({super.key, this.size = 200, this.wordmark = true});

  /// Width of the shield.
  final double size;

  /// Shows the THE COACH band under the monogram.
  final bool wordmark;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(size, size * 1.12),
    painter: LogoPainter(wordmark: wordmark),
  );
}

const _navy = Color(0xFF0E1A33);
const _navy2 = Color(0xFF1C3463);
const _gold = Color(0xFFF2C230);
const _goldDark = Color(0xFFC9971A);
const _red = Color(0xFFC8102E);
const _white = Color(0xFFFFFFFF);

class LogoPainter extends CustomPainter {
  LogoPainter({this.wordmark = true, this.square = false});
  final bool wordmark;

  /// Draws on a rounded navy square instead of a shield (for the app icon).
  final bool square;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final s = w / 200; // design units: shield is 200 wide, 224 tall
    canvas.save();
    canvas.scale(s);

    final shield = square ? _square() : _shield();
    // drop shadow
    canvas.drawPath(
      shield.shift(const Offset(0, 4)),
      Paint()
        ..color = const Color(0x55000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.drawPath(
      shield,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_navy2, _navy],
        ).createShader(const Rect.fromLTWH(0, 0, 200, 224)),
    );
    // pitch stripe glow behind the monogram
    canvas.save();
    canvas.clipPath(shield);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 200, 224),
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.1, -0.15),
          radius: 0.8,
          colors: [Color(0x332E9E5B), Color(0x002E9E5B)],
        ).createShader(const Rect.fromLTWH(0, 0, 200, 224)),
    );
    canvas.restore();
    canvas.drawPath(
      shield,
      Paint()
        ..color = _gold
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6,
    );
    canvas.drawPath(
      _inset(),
      Paint()
        ..color = const Color(0x55F2C230)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    if (square) canvas.translate(6, 2);
    _stumpsL(canvas);
    _letterS(canvas);
    _ball(canvas, square ? const Offset(146, 54) : const Offset(150, 52), 20);
    if (wordmark) _band(canvas);
    canvas.restore();
  }

  Path _shield() => Path()
    ..moveTo(18, 14)
    ..quadraticBezierTo(100, -4, 182, 14)
    ..lineTo(182, 120)
    ..cubicTo(182, 170, 140, 200, 100, 220)
    ..cubicTo(60, 200, 18, 170, 18, 120)
    ..close();

  Path _square() => Path()..addRRect(RRect.fromLTRBR(4, 4, 196, 196, const Radius.circular(42)));

  Path _inset() => square
      ? (Path()..addRRect(RRect.fromLTRBR(10, 10, 190, 190, const Radius.circular(36))))
      : (Path()
          ..moveTo(28, 23)
          ..quadraticBezierTo(100, 7, 172, 23)
          ..lineTo(172, 120)
          ..cubicTo(172, 163, 136, 189, 100, 207)
          ..cubicTo(64, 189, 28, 163, 28, 120)
          ..close());

  void _stumpsL(Canvas c) {
    final top = square ? 46.0 : 44.0, bottom = square ? 150.0 : 140.0;
    final p = Paint()..color = _white;
    // three stumps
    for (final x in [42.0, 54.0, 66.0]) {
      c.drawRRect(RRect.fromLTRBR(x, top + 6, x + 8, bottom, const Radius.circular(3)), p);
    }
    // bails
    c.drawRRect(RRect.fromLTRBR(40, top, 59, top + 4, const Radius.circular(2)), Paint()..color = _gold);
    c.drawRRect(RRect.fromLTRBR(55, top, 76, top + 4, const Radius.circular(2)), Paint()..color = _gold);
    // foot of the L: a crease line
    c.drawRRect(RRect.fromLTRBR(40, bottom - 2, 100, bottom + 8, const Radius.circular(4)), p);
  }

  void _letterS(Canvas c) {
    final tp = TextPainter(
      text: TextSpan(
        text: 'S',
        style: TextStyle(
          fontFamily: 'Roboto',
          fontWeight: FontWeight.w900,
          fontStyle: FontStyle.italic,
          fontSize: square ? 116 : 110,
          height: 1,
          foreground: Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFFFE07A), _gold, _goldDark],
            ).createShader(const Rect.fromLTWH(80, 40, 90, 110)),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, Offset(square ? 92 : 90, square ? 42 : 36));
  }

  void _ball(Canvas c, Offset o, double r) {
    c.drawCircle(o.translate(1.5, 2.5), r, Paint()..color = const Color(0x66000000));
    c.drawCircle(
      o,
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.4),
          colors: const [Color(0xFFF0485F), _red, Color(0xFF7A0A1C)],
          stops: const [0, 0.55, 1],
        ).createShader(Rect.fromCircle(center: o, radius: r)),
    );
    // seam: two stitched curves across the ball
    c.save();
    c.clipPath(Path()..addOval(Rect.fromCircle(center: o, radius: r)));
    final seam = Paint()
      ..color = const Color(0xFFFFF4E0)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3;
    final cc = o.translate(-r * 1.25, r * 1.25);
    for (final rr in [r * 1.62, r * 1.82]) {
      c.drawCircle(cc, rr, seam);
    }
    final st = Paint()
      ..color = const Color(0xFFFFF4E0)
      ..strokeWidth = 1;
    for (var i = 0; i < 9; i++) {
      final a = -1.45 + i * 0.13;
      final m = cc + Offset(math.cos(a), math.sin(a)) * (r * 1.72);
      final n = Offset(math.cos(a + 0.9), math.sin(a + 0.9)) * 2.2;
      c.drawLine(m - n, m + n, st);
    }
    c.restore();
    // shine
    c.drawCircle(o.translate(-r * 0.4, -r * 0.45), r * 0.22, Paint()..color = const Color(0x55FFFFFF));
  }

  void _band(Canvas c) {
    final band = Path()
      ..moveTo(4, 156)
      ..lineTo(196, 156)
      ..lineTo(188, 171)
      ..lineTo(196, 186)
      ..lineTo(4, 186)
      ..lineTo(12, 171)
      ..close();
    c.drawPath(band.shift(const Offset(0, 3)), Paint()..color = const Color(0x66000000));
    c.drawPath(
      band,
      Paint()
        ..shader = const LinearGradient(colors: [_goldDark, _gold, _goldDark])
            .createShader(const Rect.fromLTWH(0, 156, 200, 30)),
    );
    final tp = TextPainter(
      text: const TextSpan(
        text: 'THE COACH',
        style: TextStyle(
          fontFamily: 'Roboto',
          fontWeight: FontWeight.w900,
          fontSize: 19,
          letterSpacing: 4.5,
          color: _navy,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, Offset(100 - tp.width / 2 + 2.2, 171 - tp.height / 2));
  }

  @override
  bool shouldRepaint(LogoPainter old) => old.wordmark != wordmark || old.square != square;
}

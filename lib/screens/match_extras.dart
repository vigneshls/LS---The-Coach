import 'dart:math' as math;

import 'package:cricket_engine/cricket_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../match_controller.dart';

const _gold = Color(0xFFF2C230);
const _soft = Color(0xB3FFFFFF);
const _white = TextStyle(color: Colors.white, fontSize: 12);

/// The pitch report, the weather and the toss, shown before the first ball.
class ConditionsCard extends StatelessWidget {
  const ConditionsCard({super.key, required this.c});
  final MatchController c;

  @override
  Widget build(BuildContext context) {
    final m = c.match;
    final weather = c.setup.weather;
    return Container(
      key: const Key('conditions'),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: const Color(0xD90E1A33),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0x33FFFFFF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'PITCH & WEATHER',
            style: TextStyle(color: _gold, fontWeight: FontWeight.w900, fontSize: 11, letterSpacing: 1),
          ),
          const SizedBox(height: 2),
          Text('Pitch: ${m.pitchText}', style: _white),
          if (weather) Text('Weather: ${weatherNames[m.weather]}. ${weatherEffects[m.weather]}', style: _white),
          if (weather && m.showers) const Text('Showers forecast: rain may shorten the chase.', style: _white),
          const SizedBox(height: 2),
          Text(
            c.tossPending ? 'You won the toss. Bat or bowl?' : c.tossLine,
            style: const TextStyle(color: _gold, fontSize: 12, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

/// Instructions for the two batters in, and who goes in next.
class BatterCalls extends StatelessWidget {
  const BatterCalls({super.key, required this.c});
  final MatchController c;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (context, _) {
      final inn = c.inn;
      final atCrease = [inn.strikerPlayer, inn.nonStrikerPlayer];
      final next = c.yetToBat;
      return ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        children: [
          const Text(
            'BATTER CALLS',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, letterSpacing: 1),
          ),
          const SizedBox(height: 4),
          const Text(
            'Anchor: one step safer than the team call. Go hard: one step bolder.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _soft, fontSize: 11),
          ),
          for (final p in atCrease) ...[
            const SizedBox(height: 10),
            Text(
              '${p.name}${p == inn.strikerPlayer ? ' (on strike)' : ''} · ${inn.batterRuns[p.id] ?? 0} '
              '(${inn.batterBalls[p.id] ?? 0})',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            SegmentedButton<int>(
              key: Key('intent_${p.id}'),
              style: SegmentedButton.styleFrom(
                foregroundColor: Colors.white,
                selectedForegroundColor: const Color(0xFF0E1A33),
                selectedBackgroundColor: _gold,
              ),
              segments: [for (final e in batterIntentNames.entries) ButtonSegment(value: e.key, label: Text(e.value))],
              selected: {c.intents[p.id] ?? 0},
              onSelectionChanged: (s) => c.setIntent(p.id, s.first),
            ),
          ],
          if (next.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text(
              'IN NEXT (a nightwatchman, or a change of order)',
              style: TextStyle(color: _gold, fontWeight: FontWeight.w900, fontSize: 11),
            ),
            for (final (i, p) in next.indexed)
              ListTile(
                key: Key('next_${p.id}'),
                dense: true,
                title: Text(p.name, style: const TextStyle(color: Colors.white)),
                subtitle: Text(
                  'Bat ${p.batRating}${p.bowls ? ' · Bowl ${p.bowlRating}' : ''}',
                  style: const TextStyle(color: _soft),
                ),
                trailing: i == 0
                    ? const Text(
                        'NEXT IN',
                        style: TextStyle(color: _gold, fontWeight: FontWeight.w900, fontSize: 11),
                      )
                    : TextButton(
                        onPressed: () {
                          final err = c.sendInNext(p);
                          if (err != null) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
                        },
                        child: const Text('SEND IN NEXT', style: TextStyle(color: _gold)),
                      ),
              ),
          ],
        ],
      );
    },
  );
}

/// Ball-by-ball commentary for the whole match, newest first.
class CommentaryFeed extends StatelessWidget {
  const CommentaryFeed({super.key, required this.c});
  final MatchController c;

  @override
  Widget build(BuildContext context) {
    final balls = c.commentary;
    if (balls.isEmpty) return const Center(child: Text('No balls bowled yet.', style: _white));
    return ListView.builder(
      key: const Key('commentary_feed'),
      itemCount: balls.length,
      itemBuilder: (context, i) {
        final e = balls[i];
        final head = '${e.over}.${e.ball}';
        final big = e.wicket.isNotEmpty || e.runsBatter >= 4;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 38,
                child: Text(
                  head,
                  style: TextStyle(color: big ? _gold : _soft, fontWeight: FontWeight.w800, fontSize: 12),
                ),
              ),
              Expanded(
                child: Text(
                  e.text,
                  style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: big ? FontWeight.w700 : null),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Wagon wheel and pitch map for one batter or one bowler, or a whole innings.
class ShotCharts extends StatefulWidget {
  const ShotCharts({super.key, required this.match, this.dark = true});
  final Match match;
  final bool dark;

  @override
  State<ShotCharts> createState() => _ShotChartsState();
}

class _ShotChartsState extends State<ShotCharts> {
  late int innings = widget.match.innings.length - 1;
  String? who; // a batter or bowler name; null for everyone

  @override
  Widget build(BuildContext context) {
    final m = widget.match;
    final inn = m.innings[innings];
    final fg = widget.dark ? Colors.white : Theme.of(context).colorScheme.onSurface;
    final batters = {for (final e in inn.events) e.batter};
    final bowlers = {for (final e in inn.events) e.bowler};
    final events = inn.events.where((e) => who == null || e.batter == who || e.bowler == who).toList();
    final style = TextStyle(color: fg, fontSize: 12);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: DropdownButton<int>(
                key: const Key('chart_innings'),
                isExpanded: true,
                dropdownColor: widget.dark ? const Color(0xFF13233F) : null,
                value: innings,
                items: [
                  for (final (i, x) in m.innings.indexed)
                    DropdownMenuItem(
                      value: i,
                      child: Text('${x.batting} ${x.runs}/${x.wickets}', style: style),
                    ),
                ],
                onChanged: (v) => setState(() {
                  innings = v!;
                  who = null;
                }),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButton<String?>(
                key: const Key('chart_player'),
                isExpanded: true,
                dropdownColor: widget.dark ? const Color(0xFF13233F) : null,
                value: who,
                items: [
                  DropdownMenuItem(value: null, child: Text('Everyone', style: style)),
                  for (final b in batters)
                    DropdownMenuItem(
                      value: b,
                      child: Text('Bat: $b', style: style),
                    ),
                  for (final b in bowlers)
                    DropdownMenuItem(
                      value: b,
                      child: Text('Bowl: $b', style: style),
                    ),
                ],
                onChanged: (v) => setState(() => who = v),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Expanded(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  children: [
                    Text('Wagon wheel', style: style.copyWith(fontWeight: FontWeight.w800)),
                    Expanded(
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: CustomPaint(key: const Key('wagon_wheel'), painter: WagonWheelPainter(events)),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  children: [
                    Text('Pitch map', style: style.copyWith(fontWeight: FontWeight.w800)),
                    Expanded(
                      child: AspectRatio(
                        aspectRatio: 0.55,
                        child: CustomPaint(key: const Key('pitch_map'), painter: PitchMapPainter(events)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Text(
          'Lines: 1s and 2s white, 3s blue, 4s gold, 6s red. Dots on the pitch: red for wickets.',
          style: style.copyWith(fontSize: 10),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

class WagonWheelPainter extends CustomPainter {
  WagonWheelPainter(this.events);
  final List<BallEvent> events;

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.min(size.width, size.height) / 2;
    final c = Offset(size.width / 2, size.height / 2);
    canvas.drawCircle(c, r, Paint()..color = const Color(0xFF2E7D32));
    canvas.drawCircle(
      c,
      r * 0.58,
      Paint()
        ..color = const Color(0x55FFFFFF)
        ..style = PaintingStyle.stroke,
    );
    final striker = c + Offset(0, r * 0.18);
    canvas.drawRect(
      Rect.fromCenter(center: c + Offset(0, r * 0.02), width: r * 0.06, height: r * 0.36),
      Paint()..color = const Color(0xFFD7C48A),
    );
    for (final e in events) {
      final runs = e.runsBatter;
      if (runs == 0 || e.extraType == 'bye' || e.extraType == 'wide') continue;
      final len = switch (runs) {
        1 => 0.35,
        2 => 0.6,
        3 => 0.78,
        _ => 0.98,
      };
      final color = switch (runs) {
        4 => const Color(0xFFF2C230),
        6 => const Color(0xFFEF4444),
        3 => const Color(0xFF60A5FA),
        _ => const Color(0xCCFFFFFF),
      };
      final end = c + Offset(math.cos(e.angle), math.sin(e.angle)) * (r * len);
      canvas.drawLine(
        striker,
        end,
        Paint()
          ..color = color
          ..strokeWidth = runs >= 4 ? 1.8 : 1.1,
      );
    }
  }

  @override
  bool shouldRepaint(covariant WagonWheelPainter old) => old.events.length != events.length;
}

class PitchMapPainter extends CustomPainter {
  PitchMapPainter(this.events);
  final List<BallEvent> events;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final strip = Rect.fromLTWH(w * 0.2, 0, w * 0.6, h);
    canvas.drawRect(strip, Paint()..color = const Color(0xFFD7C48A));
    final line = Paint()
      ..color = const Color(0xCCFFFFFF)
      ..strokeWidth = 1.5;
    // batter's crease at the bottom; length bands: yorker, full, good, short
    canvas.drawLine(Offset(strip.left, h * 0.92), Offset(strip.right, h * 0.92), line);
    canvas.drawRect(
      Rect.fromCenter(center: Offset(w / 2, h * 0.95), width: w * 0.1, height: h * 0.04),
      Paint()..color = const Color(0xFF6B4F2A),
    );
    final band = Paint()..color = const Color(0x22000000);
    for (final y in [0.8, 0.6, 0.35]) {
      canvas.drawLine(Offset(strip.left, h * y), Offset(strip.right, h * y), band..strokeWidth = 1);
    }
    for (final e in events) {
      if (e.extraType == 'wide' && e.line.abs() < 0.9) continue;
      // length 0 (yorker) near the batter, 1 (bouncer) far down the pitch
      final y = h * (0.9 - 0.75 * e.length);
      final x = w / 2 + e.line * w * 0.28;
      final color = e.wicket.isNotEmpty
          ? const Color(0xFFEF4444)
          : e.runsBatter >= 4
          ? const Color(0xFF1D4ED8)
          : const Color(0xFF111827);
      canvas.drawCircle(Offset(x, y), e.wicket.isNotEmpty ? 4 : 2.6, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant PitchMapPainter old) => old.events.length != events.length;
}

import 'dart:math' as math;

import 'package:cricket_engine/cricket_engine.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../game_speed.dart';
import '../sfx.dart';
import 'broadcast_painter.dart';
import 'field_painter.dart';
import 'scene.dart';

/// Builds the controls and scoreboard drawn over the ground for one frame.
typedef GroundOverlay = Widget Function(BuildContext context, Frame frame, List<BallPlan> plans);

/// The 2D ground seen from above. Plays [events] ball by ball whenever a new over arrives, with
/// bat, stumps and crowd sounds, and walks the fielders to [field] when it changes.
class GroundView extends StatefulWidget {
  const GroundView({
    super.key,
    required this.events,
    required this.field,
    this.spots,
    required this.batting,
    required this.bowling,
    this.onBallsShown,
    this.idleText = 'Make your call, then play the over.',
    this.overlay,
    this.redBall = false,
    this.broadcast = false,
    this.notices = const [],
    this.resumed = false,
  });

  /// The first ball's delivery was already shown before a review was decided: start it at its call.
  final bool resumed;

  /// TV view from behind the bowler instead of the top-down view.
  final bool broadcast;

  /// Lines shown as the over starts, such as a change of bowler or field.
  final List<String> notices;

  /// Tests use a red ball.
  final bool redBall;

  final List<BallEvent> events;
  final FieldPreset field;

  /// A field placed fielder by fielder, drawn instead of [field] when set.
  final Spots? spots;
  final String batting, bowling;
  final String idleText;
  final GroundOverlay? overlay;

  /// Called as each ball's result is shown, with how many balls are now shown.
  final ValueChanged<int>? onBallsShown;

  @override
  State<GroundView> createState() => _GroundViewState();
}

class _GroundViewState extends State<GroundView> with TickerProviderStateMixin {
  late final AnimationController _over = AnimationController(vsync: this, value: 1)
    ..addListener(_report)
    ..addListener(_sounds);
  double _lastT = 0;
  late final AnimationController _glide = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
    value: 1,
  );
  Spots get _wanted => widget.spots ?? fieldSpots[widget.field]!;
  late Spots _fromField = _wanted;
  late Spots _shownField = _wanted;
  List<BallPlan> _plans = const [];
  int _reported = -1;

  @override
  void initState() {
    super.initState();
    _plans = _plan(widget.events);
    GameSpeed.value.addListener(_speedChanged);
  }

  /// Real time of the over at the chosen speed: the scene's own clock is unchanged.
  Duration get _overDuration => Duration(milliseconds: (_seconds * 1000 / GameSpeed.value.value).round());

  /// A new speed takes effect at once, from where the over has got to.
  void _speedChanged() {
    if (_plans.isEmpty) return;
    _over.duration = _overDuration;
    if (_over.isAnimating) _over.forward(from: _over.value);
  }

  List<BallPlan> _plan(List<BallEvent> events) => [
    for (var k = 0; k < events.length; k++)
      planBall(events[k], widget.field, resumed: k == 0 && widget.resumed, spots: _wanted),
  ];

  double get _seconds => overSeconds(_plans);

  void _report() {
    final t = _over.value * _seconds;
    var done = 0;
    final starts = ballStarts(_plans);
    for (var k = 0; k < _plans.length; k++) {
      if (t >= starts[k] + _plans[k].timeOf(labelStart) || _over.value >= 1) done++;
    }
    if (done != _reported) {
      _reported = done;
      final cb = widget.onBallsShown;
      if (cb == null) return;
      if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
        WidgetsBinding.instance.addPostFrameCallback((_) => cb(done));
      } else {
        cb(done);
      }
    }
  }

  /// Sound cues of one ball: (seconds into the ball, cue).
  static List<(double, Cue)> _cues(BallPlan b) => [
    if (b.shot != Shot.wide) (shotStart * 0.867, Cue.bounce), // the ball pitches
    if (b.shot != Shot.wide &&
        b.shot != Shot.bye &&
        b.shot != Shot.bowled &&
        b.shot != Shot.stumped &&
        b.shot != Shot.lbw)
      (shotStart * 0.97, Cue.bat),
    if (b.shot == Shot.lbw) (shotStart * 0.97, Cue.pad),
    if (b.shot == Shot.bowled) (shotStart + 0.02, Cue.stumps),
    if (b.shot == Shot.stumped) (shotStart + 0.5, Cue.stumps),
    if (b.shot == Shot.caught) (labelStart - 0.05, Cue.catchBall),
    if (b.shot == Shot.runOut) (labelStart - 0.15, Cue.stumps),
    if (b.shot == Shot.four) (labelStart - 0.1, Cue.cheer),
    // a wicket's roar comes just after the catch or the stumps, so that sound is heard first
    if (b.shot == Shot.six) (labelStart, Cue.bigCheer),
    if (b.wicket) (labelStart + 0.2, Cue.bigCheer),
  ];

  /// Set when the coach skips to the end of the over, so the skipped balls stay quiet.
  bool _skipped = false;

  void _sounds() {
    final t = _over.value * _seconds;
    final from = _lastT;
    _lastT = t;
    // A slow frame on a phone can jump well past half a second; 0.6.0 went silent then. Only a skip
    // or a restart keeps quiet now.
    if (_skipped || t <= from) return;
    final starts = ballStarts(_plans);
    for (var k = 0; k < _plans.length; k++) {
      for (final (at, cue) in _cues(_plans[k])) {
        final local = _plans[k].timeOf(at);
        final when = starts[k] + local;
        // after a long stall, play only what fell in the last second, not a pile-up of old cues
        if (local >= 0 && when > from && when <= t && t - when < 1.0) Sfx.instance.play(cue);
      }
    }
  }

  void _play() {
    if (_plans.isEmpty) return;
    _over.duration = _overDuration;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _skipped = true;
      _over.value = 1;
      _report();
    } else {
      _reported = -1;
      _lastT = 0;
      _skipped = false;
      _over.forward(from: 0);
    }
  }

  @override
  void didUpdateWidget(GroundView old) {
    super.didUpdateWidget(old);
    final wanted = _wanted;
    if (wanted.length != _shownField.length || wanted.join() != _shownField.join()) {
      _fromField = _shownField.length == wanted.length ? _shownField : wanted;
      _shownField = wanted;
      _glide.forward(from: 0);
    }
    if (!identical(old.events, widget.events)) {
      _plans = _plan(widget.events);
      _play();
    }
  }

  void _skip() {
    if (_over.isAnimating) {
      _skipped = true;
      _over.value = 1;
    } else {
      _play();
    }
  }

  @override
  void dispose() {
    GameSpeed.value.removeListener(_speedChanged);
    _over.dispose();
    _glide.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final batting = kitFor(widget.batting), bowling = kitFor(widget.bowling);
    return AnimatedBuilder(
      animation: Listenable.merge([_over, _glide]),
      builder: (context, _) {
        final playing = _over.isAnimating;
        final t = playing ? _over.value * _seconds : _seconds + 1;
        final (index, _, review) = ballAt(_plans, t);
        final frame = frameAt(
          _plans,
          t,
          _fromField,
          _shownField,
          _glide.value,
          batting,
          bowling,
          _plans.isEmpty ? widget.idleText : 'Tap the ground to watch the over again.',
        );
        return Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              key: const Key('ground_view'),
              behavior: HitTestBehavior.opaque,
              onTap: _plans.isEmpty ? null : _skip,
              child: CustomPaint(
                painter: widget.broadcast
                    ? BroadcastPainter(frame, redBall: widget.redBall)
                    : FieldPainter(frame, redBall: widget.redBall),
              ),
            ),
            if (frame.label != null)
              IgnorePointer(
                child: Align(
                  alignment: const Alignment(0, -0.55),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 40),
                    child: ResultBanner(text: frame.label!, shot: frame.labelShot!),
                  ),
                ),
              ),
            if (playing && widget.notices.isNotEmpty && t < 2.4)
              IgnorePointer(
                child: Align(
                  alignment: const Alignment(0, -0.82),
                  child: NoticeStrip(lines: widget.notices, fade: t < 0.3 ? t / 0.3 : (t > 2.0 ? (2.4 - t) / 0.4 : 1)),
                ),
              ),
            if (playing && review != null)
              IgnorePointer(
                child: Align(
                  alignment: const Alignment(0, -0.2),
                  child: DrsPanel(drs: _plans[index].drs!, progress: review),
                ),
              ),
            if (widget.overlay != null) widget.overlay!(context, frame, _plans),
          ],
        );
      },
    );
  }
}

/// The big outlined word shown after each ball, such as SIX! or BOWLED!
class ResultBanner extends StatelessWidget {
  const ResultBanner({super.key, required this.text, required this.shot});
  final String text;
  final Shot shot;

  @override
  Widget build(BuildContext context) {
    final out =
        shot == Shot.bowled || shot == Shot.lbw || shot == Shot.stumped || shot == Shot.caught || shot == Shot.runOut;
    final big = shot == Shot.four || shot == Shot.six;
    final (top, bottom) = out
        ? (const Color(0xFFFF6B5E), const Color(0xFFC62828))
        : big
        ? (const Color(0xFFFFE27A), const Color(0xFFF59E0B))
        : (Colors.white, const Color(0xFFCFE3FF));
    final size = big || out ? (shot == Shot.six ? 64.0 : 54.0) : 34.0;
    final style = TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w900,
      fontStyle: FontStyle.italic,
      letterSpacing: 1.5,
      height: 1,
    );
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Stack(
          children: [
            Text(
              text,
              style: style.copyWith(
                foreground: Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = size / 6
                  ..strokeJoin = StrokeJoin.round
                  ..color = const Color(0xFF0E1A33),
              ),
            ),
            Text(
              text,
              style: style.copyWith(
                foreground: Paint()
                  ..shader = LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [top, bottom],
                  ).createShader(Rect.fromLTWH(0, 0, 10, size)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One ball of the over as a small round chip: runs, W, Wd and so on.
class BallChip extends StatelessWidget {
  const BallChip({super.key, required this.plan, required this.shown});
  final BallPlan plan;
  final bool shown;

  @override
  Widget build(BuildContext context) {
    var bg = const Color(0x33FFFFFF), fg = Colors.white;
    if (shown) {
      if (plan.wicket) {
        (bg, fg) = (const Color(0xFFE53935), Colors.white);
      } else if (plan.shot == Shot.four || plan.shot == Shot.six) {
        (bg, fg) = (const Color(0xFFF2C230), const Color(0xFF3B2F05));
      } else {
        (bg, fg) = (Colors.white, const Color(0xFF13233F));
      }
    }
    return Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0x66FFFFFF), width: 1.5),
      ),
      child: Text(
        shown ? plan.chip : '',
        style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 12),
      ),
    );
  }
}

/// A short line at the top of the ground as the over starts: change of bowler, field change.
class NoticeStrip extends StatelessWidget {
  const NoticeStrip({super.key, required this.lines, required this.fade});
  final List<String> lines;
  final double fade;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: fade.clamp(0.0, 1.0),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, l) in lines.indexed)
          Container(
            key: i == 0 ? const Key('notice') : Key('notice_$i'),
            margin: const EdgeInsets.only(bottom: 4),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xE60E1A33),
              borderRadius: BorderRadius.circular(8),
              border: const Border(left: BorderSide(color: Color(0xFFF2C230), width: 4)),
            ),
            constraints: const BoxConstraints(maxWidth: 320),
            child: Text(
              l,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13),
            ),
          ),
      ],
    ),
  );
}

/// The review on screen: the umpire's call, who reviewed, each ball-tracking check in turn,
/// then the final decision.
class DrsPanel extends StatelessWidget {
  const DrsPanel({super.key, required this.drs, required this.progress});
  final Drs drs;
  final double progress;

  @override
  Widget build(BuildContext context) {
    // 0-0.15 umpire, 0.15-0.3 review, checks share 0.3-0.8, verdict from 0.8
    final n = drs.checks.length;
    final shownChecks = progress < 0.3 ? 0 : ((progress - 0.3) / (0.5 / n)).floor() + 1;
    const gold = Color(0xFFF2C230);
    Widget row(String a, String b, {Color colour = Colors.white}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(
            width: 92,
            child: Text(
              a,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
          Expanded(
            child: Text(
              b,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: colour, fontSize: 13, fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
    );
    Color checkColour(String v) => v == 'IN LINE' || v == 'HITTING'
        ? const Color(0xFFF87171)
        : (v == "UMPIRE'S CALL" ? gold : const Color(0xFF4ADE80));
    return Container(
      key: const Key('drs_panel'),
      width: 260,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: BoxDecoration(
        color: const Color(0xF00E1A33),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: gold, width: 1.5),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'DRS · DECISION REVIEW',
            style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 12, letterSpacing: 1),
          ),
          const SizedBox(height: 6),
          row('Umpire', drs.umpire),
          if (progress >= 0.15) row('Review', drs.reviewer),
          for (var k = 0; k < math.min(shownChecks, n); k++)
            row(drs.checks[k].$1, drs.checks[k].$2, colour: checkColour(drs.checks[k].$2)),
          if (progress >= 0.8) ...[
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 6),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: drs.out ? const Color(0xFFDC2626) : const Color(0xFF16A34A),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                drs.verdict,
                key: const Key('drs_verdict'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

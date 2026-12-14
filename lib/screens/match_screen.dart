import 'dart:math' as math;

import 'package:cricket_engine/cricket_engine.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../game_speed.dart';
import '../match_controller.dart';
import '../session.dart';
import '../sfx.dart';
import '../view/sound_panel.dart';
import '../view/depth.dart';
import '../view/ground_view.dart';
import '../view/scene.dart';
import 'field_editor.dart';
import 'match_extras.dart';
import 'saves.dart';
import 'scorecard.dart';
import 'spell_planner.dart';

const aggressionLabels = {1: 'Defend', 2: 'Careful', 3: 'Normal', 4: 'Push on', 5: 'All-out attack'};
const aggressionShort = {1: 'DEFEND', 2: 'CAREFUL', 3: 'NORMAL', 4: 'PUSH ON', 5: 'ATTACK'};
const fieldLabels = {
  FieldPreset.attacking: 'Attacking',
  FieldPreset.balanced: 'Balanced',
  FieldPreset.defensive: 'Defensive',
};

const _ink = Color(0xFF0E1A33);
const _panel = Color(0xFF13233F);
const _gold = Color(0xFFF2C230);
const _soft = Color(0xB3FFFFFF);

/// The match: score at the top, the 2D ground in the middle, and every control in one panel at the
/// bottom (calls, PLAY OVER, SIM INNINGS, plus Scorecard and Log tabs).
class MatchScreen extends StatefulWidget {
  const MatchScreen({super.key, required this.session, this.tutorial = false});
  final GameSession session;

  /// Shows the guided first match's steps over the ground.
  final bool tutorial;

  @override
  State<MatchScreen> createState() => _MatchScreenState();
}

class _MatchScreenState extends State<MatchScreen> {
  static const _viewKey = 'view_broadcast';
  bool broadcast = true;

  MatchController get c => widget.session.match!;
  int step = 0;
  bool tutorialClosed = false;

  bool get _tutorialOn => widget.tutorial && !tutorialClosed;
  bool get _showConditions =>
      !c.finished && c.match.innings.length == 1 && c.inn.legalBalls == 0 && c.inn.events.isEmpty;

  void _nextStep() {
    if (step + 1 >= tutorialSteps.length) return _endTutorial();
    setState(() => step++);
  }

  void _endTutorial() {
    setState(() => tutorialClosed = true);
    final p = widget.session.data.profile;
    p.tutorialDone = true;
    p.save();
  }

  @override
  void initState() {
    super.initState();
    Sfx.instance.crowd(true);
    SharedPreferences.getInstance().then((p) {
      final v = p.getBool(_viewKey);
      if (v != null && mounted && v != broadcast) setState(() => broadcast = v);
    });
  }

  @override
  void dispose() {
    Sfx.instance.crowd(false);
    super.dispose();
  }

  void _toggleView() {
    setState(() => broadcast = !broadcast);
    SharedPreferences.getInstance().then((p) => p.setBool(_viewKey, broadcast));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        return Scaffold(
          backgroundColor: _ink,
          body: Stack(
            children: [
              Positioned.fill(
                child: GroundView(
                  events: c.lastOver,
                  field: c.shownField,
                  spots: c.shownSpots,
                  batting: c.inn.batting,
                  bowling: c.inn.bowling,
                  redBall: c.isTest,
                  broadcast: broadcast,
                  notices: c.notices,
                  resumed: c.resumed,
                  onBallsShown: (n) => c.shownBalls.value = n,
                  idleText: c.finished
                      ? c.match.result
                      : c.tossPending
                      ? 'You won the toss. Read the pitch, then bat or bowl.'
                      : c.followOnDecision
                      ? 'You lead by ${c.match.firstInningsLead}. Decide the follow-on below.'
                      : c.youBat
                      ? 'You are batting. Set how hard to go, then play the over.'
                      : 'You are bowling. Pick your bowler and field, then play the over.',
                  overlay: (context, frame, plans) => _OverStrip(frame: frame, plans: plans),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
                    child: _TopStrip(
                      c: c,
                      broadcast: broadcast,
                      onBack: () => Navigator.of(context).maybePop(),
                      onToggle: _toggleView,
                    ),
                  ),
                ),
              ),
              if (_showConditions || _tutorialOn)
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(10, 64, 10, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_tutorialOn) _TutorialBanner(step: step, onNext: _nextStep, onSkip: _endTutorial),
                          if (_tutorialOn && _showConditions) const SizedBox(height: 6),
                          if (_showConditions) ConditionsCard(c: c),
                        ],
                      ),
                    ),
                  ),
                ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                    child: _ThinBar(c: c, session: widget.session),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Back, the score and the view switch, in one see-through strip over the top of the ground.
class _TopStrip extends StatelessWidget {
  const _TopStrip({required this.c, required this.broadcast, required this.onBack, required this.onToggle});
  final MatchController c;
  final bool broadcast;
  final VoidCallback onBack, onToggle;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: const Color(0xB30E1A33),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: const Color(0x33FFFFFF)),
    ),
    child: Row(
      children: [
        _RoundIcon(key: const Key('back'), icon: Icons.arrow_back, onTap: onBack),
        Expanded(
          child: ValueListenableBuilder<int>(
            valueListenable: c.shownBalls,
            builder: (_, _, _) => _ScoreBar(c: c),
          ),
        ),
        ValueListenableBuilder<bool>(
          valueListenable: Sfx.muted,
          builder: (_, muted, _) => _RoundIcon(
            key: const Key('sound_toggle'),
            icon: muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
            label: muted ? 'OFF' : 'ON',
            onTap: () => showModalBottomSheet<void>(
              context: context,
              backgroundColor: _panel,
              isScrollControlled: true,
              builder: (context) => DarkSafeArea(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      Padding(
                        padding: EdgeInsets.fromLTRB(16, 14, 16, 0),
                        child: Text(
                          'SOUND',
                          style: TextStyle(color: _gold, fontWeight: FontWeight.w900, letterSpacing: 1.2),
                        ),
                      ),
                      SoundSwitches(dark: true),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        ValueListenableBuilder<int>(
          valueListenable: GameSpeed.value,
          builder: (_, speed, _) => _RoundIcon(
            key: const Key('speed_toggle'),
            icon: Icons.speed_rounded,
            label: GameSpeed.label(speed),
            onTap: GameSpeed.next,
          ),
        ),
        _RoundIcon(
          key: const Key('view_toggle'),
          icon: broadcast ? Icons.grid_view_rounded : Icons.videocam_rounded,
          label: broadcast ? 'TOP' : 'TV',
          onTap: onToggle,
        ),
      ],
    ),
  );
}

class _RoundIcon extends StatelessWidget {
  const _RoundIcon({super.key, required this.icon, required this.onTap, this.label});
  final IconData icon;
  final String? label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 1, vertical: 3),
    child: Raised(
      color: _panel,
      radius: 12,
      onTap: onTap,
      child: SizedBox(
        width: 40,
        height: 44,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: Colors.white, size: 20),
            if (label != null)
              Text(
                label!,
                style: const TextStyle(color: _gold, fontSize: 9, fontWeight: FontWeight.w900),
              ),
          ],
        ),
      ),
    ),
  );
}

/// The one thin bar at the foot: your call for the over, PLAY OVER, and a menu for the rest.
class _ThinBar extends StatelessWidget {
  const _ThinBar({required this.c, required this.session});
  final MatchController c;
  final GameSession session;

  @override
  Widget build(BuildContext context) {
    final Widget row;
    if (c.finished) {
      row = _ResultBar(c: c, session: session);
    } else if (c.tossPending) {
      row = Row(
        key: const Key('toss_prompt'),
        children: [
          Expanded(
            child: _BigButton(
              key: const Key('toss_bat'),
              label: 'BAT FIRST',
              icon: Icons.sports_cricket,
              gold: true,
              height: 44,
              small: true,
              onTap: () => c.decideToss(true),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: _BigButton(
              key: const Key('toss_bowl'),
              label: 'BOWL FIRST',
              icon: Icons.sports_baseball_outlined,
              height: 44,
              small: true,
              onTap: () => c.decideToss(false),
            ),
          ),
        ],
      );
    } else if (c.reviewDecision != null) {
      final r = c.reviewDecision!;
      final left = c.yourReviewsLeft;
      row = ValueListenableBuilder<int>(
        valueListenable: c.shownBalls,
        builder: (context, shown, _) {
          if (shown < c.lastOver.length) {
            return const SizedBox(
              height: 44,
              child: Center(
                child: Text(
                  'HOWZAT?',
                  style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w800, letterSpacing: 2),
                ),
              ),
            );
          }
          return Row(
            key: const Key('review_prompt'),
            children: [
              Expanded(
                flex: 6,
                child: _BigButton(
                  key: const Key('review_yes'),
                  label: 'REVIEW ${r.umpireOut ? 'OUT' : 'NOT OUT'} ($left LEFT)',
                  icon: Icons.tv,
                  gold: true,
                  height: 44,
                  small: true,
                  onTap: () => c.decideReview(true),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                flex: 4,
                child: _BigButton(
                  key: const Key('review_no'),
                  label: 'ACCEPT',
                  height: 44,
                  small: true,
                  onTap: () => c.decideReview(false),
                ),
              ),
            ],
          );
        },
      );
    } else if (c.planPrompt) {
      row = Row(
        key: const Key('plan_prompt'),
        children: [
          Expanded(
            flex: 6,
            child: _BigButton(
              key: const Key('plan_open'),
              label: 'PLAN SPELLS IN PAIRS',
              icon: Icons.groups_2_outlined,
              gold: true,
              height: 44,
              small: true,
              onTap: () => showSpellPlanner(context, c),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            flex: 4,
            child: _BigButton(
              key: const Key('plan_skip'),
              label: 'COMPUTER PICKS',
              height: 44,
              small: true,
              onTap: () => c.setPlan(SpellPlan(c.inn.oversDone, const [])),
            ),
          ),
        ],
      );
    } else if (c.followOnDecision) {
      row = Row(
        children: [
          Expanded(
            child: _BigButton(
              key: const Key('enforce'),
              label: 'ENFORCE FOLLOW-ON',
              gold: true,
              height: 44,
              small: true,
              onTap: () => c.decideFollowOn(true),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: _BigButton(
              key: const Key('bat_again'),
              label: 'BAT AGAIN',
              height: 44,
              small: true,
              onTap: () => c.decideFollowOn(false),
            ),
          ),
        ],
      );
    } else {
      final chip = c.youBat
          ? 'BAT: ${aggressionShort[c.aggression]}'
          : '${(c.bowler?.name ?? 'Pick bowler').split(' ').last.toUpperCase()} · '
                '${c.customField != null ? 'CUSTOM' : fieldLabels[c.field]!.toUpperCase()}';
      row = Row(
        children: [
          Expanded(
            flex: 5,
            child: _BigButton(
              key: const Key('calls_chip'),
              label: chip,
              icon: c.youBat ? Icons.sports_cricket : Icons.sports_baseball_outlined,
              height: 44,
              small: true,
              onTap: () => _showCalls(context),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            flex: 4,
            child: _BigButton(
              key: const Key('play_over'),
              label: 'PLAY OVER',
              icon: Icons.play_arrow_rounded,
              gold: true,
              height: 44,
              small: true,
              onTap: () {
                final err = c.playNextOver();
                if (err != null) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
              },
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(
            width: 48,
            child: _BigButton(
              key: const Key('more'),
              label: '',
              icon: Icons.more_horiz,
              height: 44,
              onTap: () => _showMenu(context),
            ),
          ),
        ],
      );
    }
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xCC0E1A33),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x33FFFFFF)),
      ),
      child: row,
    );
  }

  void _showCalls(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: _panel,
      isScrollControlled: true,
      builder: (context) => DarkSafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
          child: ListenableBuilder(
            listenable: c,
            builder: (context, _) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: c.youBat ? 176 : math.min(390, MediaQuery.sizeOf(context).height * 0.6),
                  child: c.youBat ? _BattingCalls(c: c) : _BowlingCalls(c: c),
                ),
                const SizedBox(height: 8),
                _BigButton(
                  key: const Key('calls_done'),
                  label: 'DONE',
                  gold: true,
                  height: 42,
                  small: true,
                  onTap: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Auto play: pick how many overs the computer coach plays for you.
  void _showAutoPlay(BuildContext context) {
    final left = c.oversLeft;
    Widget tile(String key, String label, VoidCallback? onTap) => ListTile(
      key: Key(key),
      enabled: onTap != null,
      leading: Icon(Icons.fast_forward_rounded, color: onTap == null ? Colors.white38 : _gold),
      title: Text(
        label,
        style: TextStyle(color: onTap == null ? Colors.white38 : Colors.white, fontWeight: FontWeight.w700),
      ),
      onTap: onTap,
    );
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: _panel,
      builder: (context) => DarkSafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
              child: Text(
                left == null ? 'AUTO PLAY' : 'AUTO PLAY · $left OVERS LEFT',
                style: const TextStyle(color: _gold, fontWeight: FontWeight.w900, letterSpacing: 1.2),
              ),
            ),
            for (final n in c.autoPlayChoices)
              tile(
                'auto_play_$n',
                '$n overs',
                left != null && n >= left
                    ? null
                    : () {
                        Navigator.pop(context);
                        c.autoPlay(overs: n);
                      },
              ),
            tile('auto_play_innings', 'To the end of this innings', () {
              Navigator.pop(context);
              c.autoPlay();
            }),
          ],
        ),
      ),
    );
  }

  void _showMenu(BuildContext context) {
    final outer = context;
    Widget tile(String key, IconData icon, String label, VoidCallback onTap) => ListTile(
      key: Key(key),
      leading: Icon(icon, color: _gold),
      title: Text(
        label,
        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
      ),
      onTap: onTap,
    );
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: _panel,
      builder: (context) => DarkSafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!c.finished)
              tile('auto_play', Icons.fast_forward_rounded, 'Auto play', () {
                Navigator.pop(context);
                _showAutoPlay(outer);
              }),
            tile('tab_scorecard', Icons.table_rows_outlined, 'Scorecard', () {
              Navigator.pop(context);
              _sheet(outer, _ScorecardTab(c: c));
            }),
            tile('tab_commentary', Icons.chat_bubble_outline, 'Ball-by-ball commentary', () {
              Navigator.pop(context);
              _sheet(outer, CommentaryFeed(c: c));
            }),
            tile('tab_stats', Icons.radar, 'Wagon wheel and pitch map', () {
              Navigator.pop(context);
              _sheet(outer, ShotCharts(match: c.match), tall: true);
            }),
            tile('tab_log', Icons.list_alt, 'Match log', () {
              Navigator.pop(context);
              _sheet(outer, _LogTab(c: c));
            }),
            if (c.canDeclare)
              tile('declare', Icons.flag_outlined, 'Declare', () {
                Navigator.pop(context);
                _confirmDeclare(outer);
              }),
            tile('save_button', Icons.save_outlined, 'Save game', () {
              Navigator.pop(context);
              showSaveSheet(outer, session);
            }),
          ],
        ),
      ),
    );
  }

  void _sheet(BuildContext context, Widget child, {bool tall = false}) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: _panel,
      isScrollControlled: true,
      builder: (context) => DarkSafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
          child: SizedBox(height: MediaQuery.sizeOf(context).height * (tall ? 0.72 : 0.5), child: child),
        ),
      ),
    );
  }

  Future<void> _confirmDeclare(BuildContext context) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Declare at ${c.inn.runs}/${c.inn.wickets}?'),
        content: Text(c.lead >= 0 ? 'You lead by ${c.lead}.' : 'You trail by ${-c.lead}.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep batting')),
          FilledButton(
            key: const Key('confirm_declare'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Declare'),
          ),
        ],
      ),
    );
    if (yes == true) c.declare();
  }
}

/// The balls of the over and the commentary line, just above the thin bar.
class _OverStrip extends StatelessWidget {
  const _OverStrip({required this.frame, required this.plans});
  final Frame frame;
  final List<BallPlan> plans;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.bottomCenter,
    child: IgnorePointer(
      child: Padding(
        padding: EdgeInsets.only(bottom: 64 + MediaQuery.paddingOf(context).bottom, left: 10, right: 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (plans.isNotEmpty)
              Wrap(
                spacing: 6,
                alignment: WrapAlignment.center,
                children: [for (var i = 0; i < plans.length; i++) BallChip(plan: plans[i], shown: i < frame.ballsDone)],
              ),
            const SizedBox(height: 4),
            if (frame.commentary.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: const Color(0x990E1A33), borderRadius: BorderRadius.circular(8)),
                child: Text(
                  frame.commentary,
                  key: const Key('commentary'),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _BattingCalls extends StatelessWidget {
  const _BattingCalls({required this.c});
  final MatchController c;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const _CallTitle('HOW HARD TO BAT THIS OVER'),
      const SizedBox(height: 8),
      Row(
        children: [
          for (var a = 1; a <= 5; a++) ...[
            if (a > 1) const SizedBox(width: 5),
            Expanded(
              child: _BigButton(
                key: Key('aggression_$a'),
                label: aggressionShort[a]!,
                selected: c.aggression == a,
                height: 46,
                small: true,
                onTap: () => c.setAggression(a),
              ),
            ),
          ],
        ],
      ),
      const SizedBox(height: 8),
      Text(
        '${aggressionLabels[c.aggression]}: ${_hint(c.aggression)}',
        textAlign: TextAlign.center,
        style: const TextStyle(color: _soft, fontSize: 12),
      ),
      const Spacer(),
      _BigButton(
        key: const Key('batter_calls'),
        label: c.intents.isEmpty ? 'BATTER CALLS & ORDER' : 'BATTER CALLS (${c.intents.length} SET) & ORDER',
        icon: Icons.person_outline,
        height: 40,
        small: true,
        onTap: () => showModalBottomSheet<void>(
          context: context,
          backgroundColor: _panel,
          isScrollControlled: true,
          builder: (context) => DarkSafeArea(
            child: SizedBox(
              height: MediaQuery.sizeOf(context).height * 0.6,
              child: BatterCalls(c: c),
            ),
          ),
        ),
      ),
    ],
  );

  static String _hint(int a) => switch (a) {
    1 => 'protect the wicket, few runs.',
    2 => 'safe singles, rare boundaries.',
    3 => 'play on merit.',
    4 => 'look for boundaries, more risk.',
    _ => 'hit out, wickets will fall.',
  };
}

class _BowlingCalls extends StatelessWidget {
  const _BowlingCalls({required this.c});
  final MatchController c;

  @override
  Widget build(BuildContext context) {
    final inn = c.inn;
    final b = c.bowler;
    final cap = c.isTest ? '' : '/${c.match.rules.bowlerCap}';
    return ListView(
      key: const Key('bowling_calls'),
      padding: EdgeInsets.zero,
      children: [
        _BigButton(
          key: const Key('bowler_button'),
          label: b == null ? 'PICK BOWLER' : 'BOWLER: ${b.name.toUpperCase()} · ${inn.bowlerOvers[b.id] ?? 0}$cap OV',
          icon: Icons.sports_baseball_outlined,
          height: 44,
          small: true,
          onTap: () => _pickBowler(context, cap),
        ),
        const SizedBox(height: 8),
        _BigButton(
          key: const Key('spell_plan_button'),
          label: _planLabel(),
          icon: Icons.groups_2_outlined,
          height: 40,
          small: true,
          onTap: () => showSpellPlanner(context, c),
        ),
        if (c.planNote != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              c.planNote!,
              key: const Key('plan_note'),
              style: const TextStyle(color: _soft, fontSize: 11),
            ),
          ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (final f in FieldPreset.values) ...[
              if (f != FieldPreset.attacking) const SizedBox(width: 6),
              Expanded(
                child: _BigButton(
                  key: Key('field_${f.name}'),
                  label: fieldLabels[f]!.toUpperCase(),
                  selected: c.customField == null && c.field == f,
                  height: 44,
                  small: true,
                  onTap: () => c.setField(f),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 6),
        _BigButton(
          key: const Key('field_custom'),
          label: c.customField == null
              ? 'SET YOUR OWN FIELD (MAX ${c.isTest ? 9 : c.maxDeep} DEEP)'
              : 'FIELD: CUSTOM · EDIT',
          icon: Icons.edit_location_alt_outlined,
          selected: c.customField != null,
          height: 40,
          small: true,
          onTap: () => showFieldEditor(context, c),
        ),
        const SizedBox(height: 10),
        _CallTitle(b == null ? 'LINE AND LENGTH' : 'LINE AND LENGTH FOR ${b.name.split(' ').last.toUpperCase()}'),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          alignment: WrapAlignment.center,
          children: [
            for (final p in BowlingPlan.values)
              ChoiceChip(
                key: Key('line_${p.name}'),
                label: Text(bowlingPlanNames[p]!),
                selected: c.linePlan == p,
                onSelected: b == null ? null : (_) => c.setLinePlan(p),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          bowlingPlanHints[c.linePlan]!,
          key: const Key('line_hint'),
          textAlign: TextAlign.center,
          style: const TextStyle(color: _soft, fontSize: 11),
        ),
      ],
    );
  }

  String _planLabel() {
    final at = c.plan?.spellAt(c.inn.oversDone);
    if (at == null) return c.plan == null ? 'PLAN SPELLS IN PAIRS' : 'PLAN DONE · PLAN MORE SPELLS';
    final (s, start) = at;
    String last(String id) => c.nameOf(id).split(' ').last.toUpperCase();
    return 'SPELL: ${last(s.a)} & ${last(s.b)} · OVERS ${start + 1}–${start + s.overs}';
  }

  void _pickBowler(BuildContext context, String cap) {
    final inn = c.inn;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: _panel,
      builder: (context) => DarkSafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(padding: EdgeInsets.fromLTRB(16, 16, 16, 4), child: _CallTitle('PICK YOUR BOWLER')),
            for (final (i, p) in c.bowlerOptions.indexed)
              ListTile(
                title: Text(
                  p.name,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  '${inn.bowlerOvers[p.id] ?? 0}$cap overs · ${inn.bowlerRuns[p.id] ?? 0} runs · '
                  '${inn.bowlerWkts[p.id] ?? 0} ${inn.bowlerWkts[p.id] == 1 ? 'wkt' : 'wkts'}${i == 0 ? ' · suggested' : ''}'
                  '${c.spellOverOf(p) > 0 ? ' · spell over ${c.spellOverOf(p)}' : ''}'
                  '${c.isTired(p) ? ' · TIRED' : ''}',
                  style: TextStyle(color: c.isTired(p) ? const Color(0xFFFCA5A5) : _soft),
                ),
                trailing: c.bowler?.id == p.id ? const Icon(Icons.check_circle, color: _gold) : null,
                onTap: () {
                  c.setBowler(p);
                  Navigator.pop(context);
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _ScorecardTab extends StatelessWidget {
  const _ScorecardTab({required this.c});
  final MatchController c;

  @override
  Widget build(BuildContext context) {
    final all = c.match.innings;
    // at the start of an innings, show the one just finished until a ball is bowled
    final inn = c.inn.legalBalls == 0 && c.inn.batterBalls.isEmpty && all.length > 1 ? all[all.length - 2] : c.inn;
    const style = TextStyle(color: Colors.white, fontSize: 12);
    final batted = [
      for (final p in inn.order)
        if (inn.batterBalls.containsKey(p.id) || inn.out.contains(p.id)) p,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          [for (final i in c.match.innings) '${codeFor(i.batting)} ${i.runs}/${i.wickets}${i.declared ? 'd' : ''}']
              .join('  ·  '),
          style: const TextStyle(color: _gold, fontWeight: FontWeight.w800, fontSize: 12),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              for (final p in batted)
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${p.name}${c.captains[inn.batting] == p.id ? ' (c)' : ''}${inn.out.contains(p.id) ? '' : ' *'}',
                        style: style,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text('${inn.batterRuns[p.id] ?? 0} (${inn.batterBalls[p.id] ?? 0})', style: style),
                  ],
                ),
              const Divider(color: Color(0x33FFFFFF), height: 10),
              for (final p in c.match.teams[inn.bowling]!)
                if (inn.bowlerOvers.containsKey(p.id))
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${p.name}${c.captains[inn.bowling] == p.id ? ' (c)' : ''}',
                          style: style,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        '${inn.bowlerOvers[p.id]}-${inn.bowlerRuns[p.id] ?? 0}-${inn.bowlerWkts[p.id] ?? 0}',
                        style: style,
                      ),
                    ],
                  ),
            ],
          ),
        ),
        TextButton(
          key: const Key('full_scorecard'),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ScorecardScreen(match: c.match, captains: c.captains),
            ),
          ),
          child: const Text(
            'Full scorecard',
            style: TextStyle(color: _gold, fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }
}

class _LogTab extends StatelessWidget {
  const _LogTab({required this.c});
  final MatchController c;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(color: Colors.white, fontSize: 12);
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        if (c.lastOver.isNotEmpty) ...[
          const Text(
            'Last over',
            style: TextStyle(color: _gold, fontWeight: FontWeight.w800, fontSize: 12),
          ),
          for (final e in c.lastOver) Text(e.text, style: style),
          const SizedBox(height: 6),
        ],
        const Text(
          'Match so far',
          style: TextStyle(color: _gold, fontWeight: FontWeight.w800, fontSize: 12),
        ),
        for (final l in c.log) Text(l, style: style),
      ],
    );
  }
}

class _CallTitle extends StatelessWidget {
  const _CallTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: TextAlign.center,
    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12, letterSpacing: 1),
  );
}

class _BigButton extends StatelessWidget {
  const _BigButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.gold = false,
    this.selected = false,
    this.small = false,
    this.height = 50,
  });
  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool gold, selected, small;
  final double height;

  @override
  Widget build(BuildContext context) {
    final bg = gold ? _gold : (selected ? Colors.white : const Color(0xFF223A66));
    final fg = gold || selected ? _ink : Colors.white;
    return Raised(
      color: bg,
      onTap: onTap,
      child: SizedBox(
        height: height,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[Icon(icon, color: fg, size: small ? 18 : 24), const SizedBox(width: 4)],
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: TextStyle(
                      color: fg,
                      fontWeight: FontWeight.w900,
                      fontSize: small ? 12 : 15,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScoreBar extends StatelessWidget {
  const _ScoreBar({required this.c});
  final MatchController c;

  @override
  Widget build(BuildContext context) {
    final inn = c.inn;
    final counting = c.countingScore;
    final (runs, wkts, balls) = counting ?? (inn.runs, inn.wickets, inn.legalBalls);
    final kit = kitFor(inn.batting);
    final target = inn.target;
    final m = c.match;
    String info;
    String overs;
    if (c.isTest) {
      overs = '${balls ~/ 6}.${balls % 6} OV · DAY ${m.day}';
      final lead = c.lead + (counting == null ? 0 : runs - inn.runs);
      if (c.finished) {
        info = m.result.toUpperCase();
      } else if (target != null) {
        final need = target - runs;
        info = need <= 0 ? 'TARGET REACHED' : 'NEED $need · ${c.ballsLeft ~/ 6} OVERS LEFT IN MATCH';
      } else if (inn.number == 1) {
        info = 'FIRST INNINGS · ${m.scheduledOvers - m.matchBalls ~/ 6} OVERS LEFT IN MATCH';
      } else {
        info = lead >= 0 ? 'LEAD BY $lead' : 'TRAIL BY ${-lead}';
      }
    } else {
      final limit = m.oversFor(inn);
      overs =
          '${balls ~/ 6}.${balls % 6} / $limit OV${inn.number > 2 ? ' · SUPER OVER' : ''}'
          '${m.rainApplied && inn.number == 2 ? ' · RAIN' : ''}';
      final left = limit * 6 - balls;
      final rate = balls == 0 ? 0.0 : 6 * runs / balls;
      if (target != null && !c.finished) {
        final need = target - runs;
        info = need <= 0 ? 'TARGET REACHED' : 'NEED $need FROM $left BALL${left == 1 ? '' : 'S'}';
      } else {
        info = c.finished ? m.result.toUpperCase() : 'RUN RATE ${rate.toStringAsFixed(2)}';
      }
    }
    final batters = c.finished
        ? '${c.you} ${m.runsOf(c.you)} · ${c.opponent} ${m.runsOf(c.opponent)}'
        : '${_bat(inn, inn.strikerPlayer)}*   ${_bat(inn, inn.nonStrikerPlayer)}';
    return Container(
      padding: const EdgeInsets.fromLTRB(2, 5, 4, 5),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: kit.shirt,
              border: Border.all(color: Colors.white, width: 2),
            ),
            child: Text(
              codeFor(inn.batting),
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 11),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Flexible(
                      flex: 2,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '${codeFor(inn.batting)} $runs/$wkts',
                          key: const Key('score'),
                          maxLines: 1,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 18,
                            height: 1.05,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        overs,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: _soft, fontWeight: FontWeight.w800, fontSize: 12),
                      ),
                    ),
                  ],
                ),
                Text(
                  counting != null ? 'Over in progress' : batters,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Color(0xE6FFFFFF), fontSize: 10, fontWeight: FontWeight.w600),
                ),
                Text(
                  info,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _gold, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 0.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _bat(Innings inn, Player p) => '${p.name} ${inn.batterRuns[p.id] ?? 0} (${inn.batterBalls[p.id] ?? 0})';
}

class _ResultBar extends StatelessWidget {
  const _ResultBar({required this.c, required this.session});
  final MatchController c;
  final GameSession session;

  @override
  Widget build(BuildContext context) {
    final w = c.match.winner;
    final headline = w == null
        ? (c.match.result == 'Match tied' ? 'TIED' : 'DRAWN')
        : (w == c.you ? 'YOU WON' : 'YOU LOST');
    final inComp = session.comp != null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 4, 6, 6),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '$headline  ',
                  style: TextStyle(color: w == c.you ? _gold : Colors.white, fontWeight: FontWeight.w900, fontSize: 16),
                ),
                TextSpan(
                  text: c.match.result,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13),
                ),
              ],
            ),
            key: const Key('result'),
            textAlign: TextAlign.center,
          ),
        ),
        if (PlayerLine.best(PlayerLine.ofMatch(c.match).values, w) case final b?)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              'Player of the match: ${b.name} (${b.team}) · ${b.summary}',
              key: const Key('player_of_match'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: _gold, fontWeight: FontWeight.w800, fontSize: 12),
            ),
          ),
        Row(
          children: [
            Expanded(
              child: _BigButton(
                key: const Key('result_scorecard'),
                label: 'FULL SCORECARD',
                height: 42,
                small: true,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => ScorecardScreen(match: c.match, captains: c.captains),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _BigButton(
                key: const Key('after_match'),
                label: inComp ? 'CONTINUE' : 'BACK TO START',
                gold: true,
                height: 42,
                small: true,
                onTap: () {
                  if (inComp) {
                    session.recordMatch();
                    Navigator.of(context).pop();
                  } else {
                    session.recordMatch();
                    session.match = null;
                    SaveStore.clear(SaveStore.autoKey);
                    Navigator.of(context).popUntil((r) => r.isFirst);
                  }
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// The guided first match, one step at a time.
const tutorialSteps = [
  'Welcome, coach. The ground shows every ball. TV and TOP at the top right switch the camera.',
  'Before the first ball, read the pitch and weather. If you win the toss, choose to bat or bowl.',
  'Bowling first? Plan your spells in pairs, or let the computer pick the bowlers for you.',
  'The left button at the bottom holds your calls: bowler, field, line and length, or how hard to bat.',
  'Set your own field there too, within the fielding limits, and give each batter a call or change the order.',
  'Press PLAY OVER. The over plays ball by ball; tight decisions let you call for a review.',
  'The ... menu has the scorecard, commentary, wagon wheel, pitch map, saving, and Auto play.',
  'That is all. Finish this match, or leave any time; your stats go into Records.',
];

class _TutorialBanner extends StatelessWidget {
  const _TutorialBanner({required this.step, required this.onNext, required this.onSkip});
  final int step;
  final VoidCallback onNext, onSkip;

  @override
  Widget build(BuildContext context) {
    final last = step == tutorialSteps.length - 1;
    return Container(
      key: const Key('tutorial'),
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 4),
      decoration: BoxDecoration(color: const Color(0xF2F2C230), borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'GUIDED MATCH · STEP ${step + 1} OF ${tutorialSteps.length}',
            style: const TextStyle(color: _ink, fontWeight: FontWeight.w900, fontSize: 10, letterSpacing: 1),
          ),
          const SizedBox(height: 2),
          Text(
            tutorialSteps[step],
            key: const Key('tutorial_text'),
            style: const TextStyle(color: _ink, fontWeight: FontWeight.w700, fontSize: 13),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (!last)
                TextButton(
                  key: const Key('tutorial_skip'),
                  onPressed: onSkip,
                  child: const Text('Skip guide', style: TextStyle(color: _ink)),
                ),
              FilledButton(
                key: const Key('tutorial_next'),
                style: FilledButton.styleFrom(backgroundColor: _ink, foregroundColor: Colors.white),
                onPressed: onNext,
                child: Text(last ? 'Done' : 'Next'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

import 'dart:math' as math;

import 'package:cricket_engine/cricket_engine.dart';
import 'package:flutter/foundation.dart';

/// One match between your nation and the computer's, played over by over. Every call you make is
/// recorded, so a saved match is its seed, the two XIs and the calls, and loading replays them.
class MatchController extends ChangeNotifier {
  final String format;
  final String you, opponent;
  final List<Player> yourXi, theirXi;
  final int seed;
  final Match match;
  final AiCoach ai = const AiCoach();
  List<BallEvent> lastOver = [];

  /// Lines to show as the last over starts on the ground: a new bowler, a field change.
  List<String> notices = [];
  final Map<int, List<String>> _overBowlers = {};
  final Map<int, FieldPreset> _lastField = {};

  /// Your calls so far, in order (see [_apply]).
  final List<Map<String, dynamic>> actions = [];

  /// Called after every over or decision, for the auto-save.
  VoidCallback? onProgress;

  /// Score before the last over (innings number, runs, wickets, legal balls), so the
  /// scoreboard can count up while the over plays on the ground view.
  (int, int, int, int)? beforeOver;

  /// How many balls of [lastOver] the ground view has shown so far.
  final ValueNotifier<int> shownBalls = ValueNotifier(0);

  /// The field the ground view shows: yours when you bowl, the computer's when you bat.
  FieldPreset shownField = FieldPreset.balanced;
  final List<String> log = [];

  // your calls for the next over
  Player? bowler;
  FieldPreset field = FieldPreset.balanced;
  int aggression = 3;

  MatchController(
    this.format,
    this.you,
    this.yourXi,
    this.opponent,
    this.theirXi,
    BallModel model, {
    required this.seed,
  }) : match = Match(format, you, yourXi, opponent, theirXi, model, seed: seed, manual: {you}) {
    if (match.lostOvers > 0) log.add('Rain and bad light will cost ${match.lostOvers} overs in this Test.');
    _prepareCalls();
  }

  /// A new match with a fresh random seed.
  factory MatchController.fresh(
    String format,
    String you,
    List<Player> yourXi,
    String opponent,
    List<Player> theirXi,
    BallModel model, {
    int? seed,
  }) => MatchController(format, you, yourXi, opponent, theirXi, model, seed: seed ?? math.Random().nextInt(1 << 31));

  Innings get inn => match.current;
  bool get youBat => inn.batting == you;
  bool get finished => match.finished;
  bool get isTest => match.rules.isTest;
  String get tossLine => '${match.batFirst} bat first.';

  /// You lead after two Test innings and must say whether the other side follows on.
  bool get followOnDecision => match.pendingFollowOn;

  bool get canDeclare => isTest && youBat && !finished && !followOnDecision && inn.number < 4 && inn.legalBalls > 0;

  /// Bowlers you may pick for the next over, with the computer coach's pick first.
  List<Player> get bowlerOptions {
    final legal = match.legalBowlers(inn);
    final suggested = ai.chooseBowler(match, inn);
    legal.sort((a, b) {
      if (a.id == suggested.id) return -1;
      if (b.id == suggested.id) return 1;
      return bowlingValue(match.rules, b).compareTo(bowlingValue(match.rules, a));
    });
    return legal;
  }

  void _prepareCalls() {
    if (finished || followOnDecision) return;
    if (youBat) {
      aggression = ai.chooseAggression(match, inn);
    } else {
      bowler = ai.chooseBowler(match, inn);
      field = ai.chooseField(match, inn);
      shownField = field;
    }
  }

  void setBowler(Player p) {
    bowler = p;
    notifyListeners();
  }

  void setField(FieldPreset f) {
    field = f;
    shownField = f;
    notifyListeners();
  }

  void setAggression(int a) {
    aggression = a;
    notifyListeners();
  }

  void _logOver(Innings played, List<BallEvent> over) {
    final summary = over.fold<int>(0, (a, e) => a + e.total);
    final w = over.where((e) => e.wicket.isNotEmpty).length;
    log.insert(
      0,
      'Over ${over.first.over + 1}: $summary run${summary == 1 ? '' : 's'}'
      '${w > 0 ? ', $w wicket${w == 1 ? '' : 's'}' : ''} (${played.batting} ${played.runs}/${played.wickets})',
    );
  }

  void _logBreak(int before) {
    if (finished) {
      log.insert(0, match.result);
    } else if (followOnDecision) {
      log.insert(0, 'You lead by ${match.firstInningsLead}. Decide the follow-on.');
    } else if (inn.number != before) {
      log.insert(
        0,
        inn.target != null
            ? 'Innings break: ${inn.batting} need ${inn.target} to win.'
            : 'Innings break: ${inn.batting} bat.',
      );
    }
  }

  /// Plays the next over with your call for your side and the computer's call for theirs.
  String? playNextOver() {
    if (finished || followOnDecision) return null;
    final before = inn.number;
    final snapshot = (inn.number, inn.runs, inn.wickets, inn.legalBalls);
    shownField = youBat ? ai.chooseField(match, inn) : field;
    final bowledIds = {...inn.bowlerOvers.keys};
    final innNo = inn.number;
    final prevField = _lastField[innNo];
    final action = youBat
        ? <String, dynamic>{'k': 'o', 'a': aggression}
        : <String, dynamic>{'k': 'o', 'b': bowler!.id, 'f': field.index};
    try {
      lastOver = _apply(action);
    } on ArgumentError catch (e) {
      return e.message as String;
    }
    actions.add(action);
    notices = _noticesFor(innNo, bowledIds, prevField);
    beforeOver = snapshot;
    shownBalls.value = 0;
    _logOver(match.innings[before - 1], lastOver);
    _logBreak(before);
    _prepareCalls();
    notifyListeners();
    onProgress?.call();
    return null;
  }

  List<String> _noticesFor(int innNo, Set<String> bowledIds, FieldPreset? prevField) {
    final out = <String>[];
    if (lastOver.isEmpty) return out;
    final name = lastOver.first.bowler;
    final id = [...yourXi, ...theirXi].where((p) => p.name == name).map((p) => p.id).firstOrNull;
    final spells = _overBowlers.putIfAbsent(innNo, () => []);
    if (bowledIds.isEmpty) {
      out.add('$name opens the bowling');
    } else if (id != null && !bowledIds.contains(id)) {
      out.add('Change of bowler: $name comes on');
    } else if (spells.length >= 2 && spells[spells.length - 2] != name) {
      out.add('Change of bowler: $name is back');
    }
    spells.add(name);
    if (prevField != null && prevField != shownField) {
      final label = shownField.name[0].toUpperCase() + shownField.name.substring(1);
      out.add('Field change: $label field');
    }
    _lastField[innNo] = shownField;
    return out;
  }

  /// Lets the computer coach make your calls until the innings (or match) ends.
  void simulateInnings() {
    if (finished || followOnDecision) return;
    final n = inn.number;
    while (!finished && !followOnDecision && inn.number == n) {
      lastOver = _apply(const {'k': 'ai'});
      actions.add(const {'k': 'ai'});
    }
    notices = [];
    beforeOver = null;
    log.insert(0, 'Computer coach finished the innings.');
    _logBreak(n);
    _prepareCalls();
    notifyListeners();
    onProgress?.call();
  }

  /// Declares your innings closed (Tests).
  void declare() {
    if (!canDeclare) return;
    final n = inn.number;
    _apply(const {'k': 'd'});
    actions.add(const {'k': 'd'});
    log.insert(0, '$you declare at ${match.innings[n - 1].runs}/${match.innings[n - 1].wickets}.');
    lastOver = [];
    beforeOver = null;
    _logBreak(n);
    _prepareCalls();
    notifyListeners();
    onProgress?.call();
  }

  void decideFollowOn(bool enforce) {
    if (!followOnDecision) return;
    _apply({'k': 'fo', 'e': enforce});
    actions.add({'k': 'fo', 'e': enforce});
    log.insert(0, enforce ? '$opponent follow on.' : '$you bat again.');
    lastOver = [];
    beforeOver = null;
    _prepareCalls();
    notifyListeners();
    onProgress?.call();
  }

  List<BallEvent> _apply(Map<String, dynamic> a) {
    switch (a['k']) {
      case 'o':
        if (a['a'] != null) return match.playOver(aggression: a['a'] as int);
        final p = match.teams[inn.bowling]!.firstWhere((p) => p.id == a['b']);
        return match.playOver(call: BowlingCall(p, FieldPreset.values[a['f'] as int]));
      case 'ai':
        return match.playOver();
      case 'd':
        match.declare();
        return const [];
      case 'fo':
        match.decideFollowOn(a['e'] as bool);
        return const [];
    }
    throw ArgumentError('unknown call ${a['k']}');
  }

  Map<String, dynamic> toJson() => {
    'format': format,
    'you': you,
    'opp': opponent,
    'seed': seed,
    'xi': [for (final p in yourXi) p.id],
    'their': [for (final p in theirXi) p.id],
    'calls': actions,
  };

  /// Rebuilds a saved match by replaying its calls. [squads] finds players by id.
  static MatchController fromJson(Map<String, dynamic> j, Squads squads, BallModel model) {
    Player find(String nation, String id) => squads.byNation[nation]!.firstWhere((p) => p.id == id);
    final you = j['you'] as String, opp = j['opp'] as String;
    final c = MatchController(
      j['format'] as String,
      you,
      [for (final id in j['xi'] as List) find(you, id as String)],
      opp,
      [for (final id in j['their'] as List) find(opp, id as String)],
      model,
      seed: j['seed'] as int,
    );
    for (final a in (j['calls'] as List).cast<Map<String, dynamic>>()) {
      final before = c.inn.number;
      final over = c._apply(a);
      c.actions.add(a);
      if (over.isNotEmpty) c._logOver(c.match.innings[before - 1], over);
      c._logBreak(before);
    }
    c.lastOver = [];
    c._prepareCalls();
    return c;
  }

  /// Runs needed per over in a chase, or null when not chasing.
  double? get requiredRate {
    final t = inn.target;
    if (t == null) return null;
    final balls = ballsLeft;
    return balls <= 0 ? null : 6 * (t - inn.runs) / balls;
  }

  /// Legal balls left in this innings (limited overs) or in the match (Tests).
  int get ballsLeft => isTest ? match.matchBallsLeft : match.rules.overs * 6 - inn.legalBalls;

  /// Lead (positive) or deficit of the batting side over all innings, in Tests.
  int get lead => match.runsOf(inn.batting) - match.runsOf(inn.bowling);

  /// The score to show while the over plays: (runs, wickets, legal balls), or null to show
  /// the live innings as it stands.
  (int, int, int)? get countingScore {
    final b = beforeOver;
    if (b == null || b.$1 != inn.number || shownBalls.value >= lastOver.length) return null;
    var (runs, wkts, balls) = (b.$2, b.$3, b.$4);
    for (final e in lastOver.take(shownBalls.value)) {
      runs += e.total;
      if (e.wicket.isNotEmpty) wkts++;
      if (e.legal) balls++;
    }
    return (runs, wkts, balls);
  }

  @override
  void dispose() {
    shownBalls.dispose();
    super.dispose();
  }

  double get currentRate => inn.legalBalls == 0 ? 0 : 6 * inn.runs / inn.legalBalls;
}

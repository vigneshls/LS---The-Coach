import 'dart:math' as math;

import 'package:cricket_engine/cricket_engine.dart';
import 'package:flutter/foundation.dart';

import 'view/scene.dart' show Spots, spotsOfSetup;

/// One match between your nation and the computer's, played over by over. Every call you make is
/// recorded, so a saved match is its seed, the two XIs and the calls, and loading replays them.
class MatchController extends ChangeNotifier {
  final String format;
  final String you, opponent;
  final List<Player> yourXi, theirXi;
  final int seed;
  final Match match;

  /// The computer coach's suggestions for your side.
  final AiCoach ai = const AiCoach();

  /// How well the computer coaches the other side.
  final Difficulty difficulty;

  /// Your captain (the computer's captain is its most experienced player).
  final String? captainId;
  List<BallEvent> lastOver = [];

  /// [lastOver] goes on from a ball whose review you just decided, so its delivery is not shown again.
  bool resumed = false;

  /// Balls of an over that stopped for your review decision, for the log once the over ends.
  List<BallEvent> _overSoFar = [];
  int _overInnings = 0;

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

  /// Your spell plans, by innings number. An empty plan means the computer picks each bowler.
  final Map<int, SpellPlan> plans = {};

  /// Your bowling innings is about to start and you have not planned its spells yet.
  bool planPrompt = false;

  /// Why this over's bowler is not the one your plan names, or null.
  String? planNote;

  // your calls for the next over
  Player? bowler;
  FieldPreset field = FieldPreset.balanced;
  int aggression = 3;

  /// Your field placed fielder by fielder, used instead of [field] while set.
  FieldSetup? customField;

  /// Line and length for each of your bowlers, by player id (stock when missing).
  final Map<String, BowlingPlan> linePlans = {};

  /// Your instructions for each batter, by player id: -1 anchor, 0 as called, 1 go hard.
  final Map<String, int> intents = {};

  /// How many of [Match.news] are already in the log.
  int _newsSeen = 0;

  MatchController(
    this.format,
    this.you,
    this.yourXi,
    this.opponent,
    this.theirXi,
    BallModel model, {
    required this.seed,
    bool drs = true,
    MatchSetup setup = const MatchSetup(),
    this.difficulty = Difficulty.normal,
    this.captainId,
  }) : match = Match(
         format,
         you,
         yourXi,
         opponent,
         theirXi,
         model,
         seed: seed,
         manual: {you},
         drs: drs,
         setup: setup,
         coachB: AiCoach(difficulty),
       ) {
    if (match.lostOvers > 0) log.add('Rain and bad light will cost ${match.lostOvers} overs in this Test.');
    if (setup.weather && match.showers) log.add('Showers are forecast. Rain may shorten the chase.');
    if (!match.pendingToss) log.add(match.tossLine);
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
    MatchSetup setup = const MatchSetup(),
    Difficulty difficulty = Difficulty.normal,
    String? captainId,
  }) => MatchController(
    format,
    you,
    yourXi,
    opponent,
    theirXi,
    model,
    seed: seed ?? math.Random().nextInt(1 << 31),
    setup: setup,
    difficulty: difficulty,
    captainId: captainId,
  );

  MatchSetup get setup => match.setup;

  /// Captains by team, for the scorecard.
  Map<String, String> get captains => {
    you: captainId ?? defaultCaptain(yourXi).id,
    opponent: defaultCaptain(theirXi).id,
  };

  /// You won the toss and must choose to bat or bowl.
  bool get tossPending => match.pendingToss;

  /// Bat (true) or bowl (false) after winning the toss.
  void decideToss(bool bat) {
    if (!tossPending) return;
    _apply({'k': 'ts', 'b': bat});
    actions.add({'k': 'ts', 'b': bat});
    log.insert(0, match.tossLine);
    _prepareCalls();
    notifyListeners();
    onProgress?.call();
  }

  Innings get inn => match.current;
  bool get youBat => inn.batting == you;
  bool get finished => match.finished;
  bool get isTest => match.rules.isTest;
  String get tossLine => match.pendingToss ? match.tossLine : '${match.tossLine} ${match.batFirst} bat first.';

  /// Fielders the laws allow out deep next over.
  int get maxDeep => match.maxDeepNow(inn);

  /// Where the ground view puts the fielders: your custom field, or the preset within the limits.
  Spots get shownSpots {
    if (!youBat && customField != null) return spotsOfSetup(customField!);
    return spotsOfSetup(presetSetup(shownField, isTest ? 9 : maxDeep));
  }

  /// Line and length for the bowler you have picked.
  BowlingPlan get linePlan => linePlans[bowler?.id] ?? BowlingPlan.stock;

  void setLinePlan(BowlingPlan p) {
    final b = bowler;
    if (b == null) return;
    if (p == BowlingPlan.stock) {
      linePlans.remove(b.id);
    } else {
      linePlans[b.id] = p;
    }
    notifyListeners();
  }

  /// Uses [f] as your field from the next over, or returns why it is not allowed.
  String? setCustomField(FieldSetup f) {
    final why = checkField(f, match.rules, inn.oversDone, inningsOvers: inn.oversLimit);
    if (why != null) return why;
    customField = f;
    notifyListeners();
    return null;
  }

  void setIntent(String id, int intent) {
    if (intent == 0) {
      intents.remove(id);
    } else {
      intents[id] = intent;
    }
    notifyListeners();
  }

  /// Batters of yours who have not batted yet, in order.
  List<Player> get yetToBat => youBat ? inn.order.skip(inn.nextIn).toList() : const [];

  /// Sends [p] in at the fall of the next wicket (a nightwatchman, or a change of order).
  String? sendInNext(Player p) {
    final err = match.setNextBatter(p.id);
    if (err != null) return err;
    actions.add({'k': 'nb', 'p': p.id});
    log.insert(0, '${p.name} will bat next.');
    notifyListeners();
    onProgress?.call();
    return null;
  }

  /// Which over of a spell [p] would bowl next, and whether that tires them.
  int spellOverOf(Player p) => match.spellOverFor(inn, p.id);
  bool isTired(Player p) => setup.fitness && spellOverOf(p) > freshSpell(match.rules);

  /// Every ball of the match so far with its commentary, newest first.
  List<BallEvent> get commentary => [for (final i in match.innings.reversed) ...i.events.reversed];

  void _takeNews() {
    while (_newsSeen < match.news.length) {
      log.insert(0, match.news[_newsSeen++]);
    }
  }

  /// You lead after two Test innings and must say whether the other side follows on.
  bool get followOnDecision => match.pendingFollowOn;

  /// An umpire's decision you can review now, mid-over.
  Review? get reviewDecision => match.pendingReview;

  /// Reviews your side has left in this innings.
  int get yourReviewsLeft => match.reviewsLeft(inn, you);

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
    planPrompt = false;
    planNote = null;
    if (finished || followOnDecision || tossPending) return;
    if (youBat) {
      aggression = ai.chooseAggression(match, inn);
    } else {
      planPrompt = inn.legalBalls == 0 && !plans.containsKey(inn.number) && inn.number <= (isTest ? 4 : 2);
      bowler = _plannedBowler() ?? ai.chooseBowler(match, inn);
      field = ai.chooseField(match, inn);
      shownField = field;
    }
  }

  void setBowler(Player p) {
    bowler = p;
    notifyListeners();
  }

  /// Your plan for this innings, if you made one with spells in it.
  SpellPlan? get plan => plans[inn.number]?.spells.isEmpty ?? true ? null : plans[inn.number];

  String nameOf(String id) => [...yourXi, ...theirXi].firstWhere((p) => p.id == id).name;

  /// Players you can put in a spell: the bowlers first, best first, then everyone else.
  List<Player> get spellCandidates {
    final pool = spellPool(match.rules, yourXi);
    return [...pool, ...yourXi.where((p) => !pool.contains(p))];
  }

  /// The plan to show in the planner: what is left of yours, or the computer's suggestion.
  SpellPlan get editablePlan => plan?.remainingFrom(inn.oversDone) ?? suggestedPlan;
  SpellPlan get suggestedPlan => suggestSpells(match.rules, yourXi, inn);

  List<String> planProblems(SpellPlan p) => checkSpellPlan(match.rules, inn, p, nameOf);

  /// Uses [p] for the rest of this innings, from the next over. An empty plan hands every pick to the computer.
  void setPlan(SpellPlan p) {
    plans[inn.number] = p;
    if (!youBat && !finished) {
      planPrompt = false;
      planNote = null;
      bowler = _plannedBowler() ?? ai.chooseBowler(match, inn);
    }
    notifyListeners();
    onProgress?.call();
  }

  /// The bowler your plan names for the next over, if they can bowl it.
  Player? _plannedBowler() {
    final id = plan?.bowlerFor(inn.oversDone);
    if (id == null) return null;
    final legal = match.legalBowlers(inn);
    final p = legal.where((p) => p.id == id).firstOrNull;
    if (p == null) {
      final why = id == inn.lastBowler ? 'bowled the last over' : 'has no overs left';
      planNote = '${nameOf(id)} $why, so the computer picks this over.';
    }
    return p;
  }

  void setField(FieldPreset f) {
    field = f;
    customField = null;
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
    if (tossPending) return 'Call the toss first.';
    if (finished || followOnDecision || reviewDecision != null) return null;
    final before = inn.number;
    final snapshot = (inn.number, inn.runs, inn.wickets, inn.legalBalls);
    shownField = youBat ? ai.chooseField(match, inn) : field;
    final bowledIds = {...inn.bowlerOvers.keys};
    final innNo = inn.number;
    final prevField = _lastField[innNo];
    final live = {
      for (final e in intents.entries)
        if (!inn.out.contains(e.key)) e.key: e.value,
    };
    final action = youBat
        ? <String, dynamic>{'k': 'o', 'a': aggression, if (live.isNotEmpty) 'bi': live}
        : <String, dynamic>{
            'k': 'o',
            'b': bowler!.id,
            'f': field.index,
            if (customField != null) 'cf': customField!.spots,
            if (linePlan != BowlingPlan.stock) 'pl': linePlan.index,
          };
    try {
      lastOver = _apply(action);
    } on ArgumentError catch (e) {
      return e.message as String;
    }
    actions.add(action);
    notices = [..._noticesFor(innNo, bowledIds, prevField), ...match.news.skip(_newsSeen)];
    beforeOver = snapshot;
    resumed = false;
    shownBalls.value = 0;
    _overSoFar = List.of(lastOver);
    _overInnings = before;
    if (reviewDecision != null) {
      notifyListeners();
      return null;
    }
    _endOver(before);
    return null;
  }

  /// Your answer to [reviewDecision]: the third umpire decides, then the over goes on.
  void decideReview(bool review) {
    final r = reviewDecision;
    if (r == null) return;
    final before = _overInnings;
    final played = match.innings[before - 1];
    // the score before the review: the ball is already counted, its wicket is not
    beforeOver = (played.number, played.runs, played.wickets, played.legalBalls);
    final reviewed = _overSoFar.last;
    final rest = _apply({'k': 'rv', 'y': review});
    actions.add({'k': 'rv', 'y': review});
    lastOver = [reviewed, ...rest];
    _overSoFar = [..._overSoFar, ...rest];
    notices = [];
    resumed = true;
    shownBalls.value = 0;
    if (reviewDecision != null) {
      notifyListeners();
      return;
    }
    _endOver(before);
  }

  void _endOver(int before) {
    _logOver(match.innings[before - 1], _overSoFar);
    _takeNews();
    _overSoFar = [];
    _logBreak(before);
    _prepareCalls();
    notifyListeners();
    onProgress?.call();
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
    if (!youBat && customField != null) {
      // your own field: no preset to name
    } else if (prevField != null && prevField != shownField) {
      final label = shownField.name[0].toUpperCase() + shownField.name.substring(1);
      out.add('Field change: $label field');
    }
    _lastField[innNo] = shownField;
    return out;
  }

  /// Auto play choices in overs: T20 5/10/15, ODI 10/20/30/40, Test 25/50/100.
  List<int> get autoPlayChoices => match.rules.isTest
      ? const [25, 50, 100]
      : match.rules.overs >= 50
      ? const [10, 20, 30, 40]
      : const [5, 10, 15];

  /// Overs left in this innings (null in a Test).
  int? get oversLeft => match.rules.isTest ? null : match.oversFor(inn) - inn.oversDone;

  /// Auto play to the end of this innings (or match).
  void simulateInnings() => autoPlay();

  /// Auto play: the computer coach makes your calls for [overs] overs, or to the end of the
  /// innings when [overs] is null. It stops early at the end of the innings or match.
  void autoPlay({int? overs}) {
    // anything waiting on you is decided the computer coach's way, as auto play means
    if (tossPending) decideToss(ai.tossBatFirst(match));
    for (var r = reviewDecision; r != null; r = reviewDecision) {
      decideReview(r.aiWouldReview);
    }
    if (followOnDecision) decideFollowOn(ai.enforceFollowOn(match, match.firstInningsLead));
    if (finished || followOnDecision || reviewDecision != null) return;
    final n = inn.number;
    var played = 0;
    while (!finished && !followOnDecision && inn.number == n && (overs == null || played < overs)) {
      lastOver = _apply(const {'k': 'ai'});
      actions.add(const {'k': 'ai'});
      played++;
    }
    notices = [];
    beforeOver = null;
    _takeNews();
    final ended = finished || inn.number != n || followOnDecision;
    log.insert(0, ended || overs == null ? 'Auto play finished the innings.' : 'Auto play: $played overs played.');
    if (ended) _logBreak(n);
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
        if (a['a'] != null) {
          final bi = (a['bi'] as Map?)?.map((k, v) => MapEntry(k as String, v as int));
          return match.playOver(aggression: a['a'] as int, intents: bi);
        }
        final p = match.teams[inn.bowling]!.firstWhere((p) => p.id == a['b']);
        final cf = a['cf'] == null ? null : FieldSetup(List<String>.from(a['cf'] as List));
        final pl = a['pl'] == null ? BowlingPlan.stock : BowlingPlan.values[a['pl'] as int];
        return match.playOver(call: BowlingCall(p, FieldPreset.values[a['f'] as int], cf, pl));
      case 'ts':
        match.decideToss(a['b'] as bool);
        return const [];
      case 'nb':
        final err = match.setNextBatter(a['p'] as String);
        if (err != null) throw ArgumentError(err);
        return const [];
      case 'ai':
        return match.playOver(autoReview: true);
      case 'rv':
        return match.resolveReview(a['y'] as bool);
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
    // the players exactly as they were, so the editor or a new season cannot change a replay
    'px': [
      [for (final p in yourXi) p.toList()],
      [for (final p in theirXi) p.toList()],
    ],
    if (setup != const MatchSetup()) 'setup': setup.toJson(),
    if (difficulty != Difficulty.normal) 'dif': difficulty.name,
    if (captainId != null) 'cap': captainId,
    if (customField != null) 'cf': customField!.spots,
    if (linePlans.isNotEmpty) 'lp': {for (final e in linePlans.entries) e.key: e.value.index},
    if (intents.isNotEmpty) 'bi': intents,
    'calls': actions,
    if (match.drs) 'drs': true,
    if (plans.isNotEmpty) 'plans': {for (final e in plans.entries) '${e.key}': e.value.toJson()},
  };

  /// Rebuilds a saved match by replaying its calls. [squads] finds players by id.
  static MatchController fromJson(Map<String, dynamic> j, Squads? squads, BallModel model) {
    Player find(String nation, String id) => squads!.byNation[nation]!.firstWhere((p) => p.id == id);
    final you = j['you'] as String, opp = j['opp'] as String;
    final px = j['px'] as List?;
    final c = MatchController(
      j['format'] as String,
      you,
      px != null
          ? [for (final l in px[0] as List) Player.fromList(l as List)]
          : [for (final id in j['xi'] as List) find(you, id as String)],
      opp,
      px != null
          ? [for (final l in px[1] as List) Player.fromList(l as List)]
          : [for (final id in j['their'] as List) find(opp, id as String)],
      model,
      seed: j['seed'] as int,
      drs: j['drs'] == true,
      setup: j['setup'] == null ? const MatchSetup() : MatchSetup.fromJson(j['setup'] as Map<String, dynamic>),
      difficulty: Difficulty.values.asNameMap()[j['dif']] ?? Difficulty.normal,
      captainId: j['cap'] as String?,
    );
    c.log.clear();
    if (c.match.lostOvers > 0) c.log.add('Rain and bad light will cost ${c.match.lostOvers} overs in this Test.');
    if (c.setup.weather && c.match.showers) c.log.add('Showers are forecast. Rain may shorten the chase.');
    for (final a in (j['calls'] as List).cast<Map<String, dynamic>>()) {
      final before = a['k'] == 'rv' ? c._overInnings : c.inn.number;
      final over = c._apply(a);
      c.actions.add(a);
      c._overSoFar = [...(a['k'] == 'rv' ? c._overSoFar : const <BallEvent>[]), ...over];
      c._overInnings = before;
      if (c.reviewDecision != null) continue;
      if (a['k'] == 'ts') c.log.insert(0, c.match.tossLine);
      if (a['k'] == 'nb') c.log.insert(0, '${c.nameOf(a['p'] as String)} will bat next.');
      if (c._overSoFar.isNotEmpty) c._logOver(c.match.innings[before - 1], c._overSoFar);
      c._takeNews();
      c._overSoFar = [];
      c._logBreak(before);
    }
    if (!c.match.pendingToss && !c.actions.any((a) => a['k'] == 'ts')) c.log.add(c.match.tossLine);
    if (j['cf'] != null) c.customField = FieldSetup(List<String>.from(j['cf'] as List));
    (j['lp'] as Map? ?? const {}).forEach((k, v) => c.linePlans[k as String] = BowlingPlan.values[v as int]);
    (j['bi'] as Map? ?? const {}).forEach((k, v) => c.intents[k as String] = v as int);
    final saved = (j['plans'] as Map?)?.cast<String, dynamic>() ?? const {};
    saved.forEach((k, v) => c.plans[int.parse(k)] = SpellPlan.fromJson(v as Map<String, dynamic>));
    // a save made while you were deciding a review shows that ball again
    c.lastOver = c.reviewDecision != null ? [c._overSoFar.last] : [];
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
  int get ballsLeft => isTest ? match.matchBallsLeft : match.oversFor(inn) * 6 - inn.legalBalls;

  /// Lead (positive) or deficit of the batting side over all innings, in Tests.
  int get lead => match.runsOf(inn.batting) - match.runsOf(inn.bowling);

  /// The score to show while the over plays: (runs, wickets, legal balls), or null to show
  /// the live innings as it stands.
  (int, int, int)? get countingScore {
    final b = beforeOver;
    if (b == null || b.$1 != inn.number || shownBalls.value >= lastOver.length) return null;
    var (runs, wkts, balls) = (b.$2, b.$3, b.$4);
    for (final (k, e) in lastOver.take(shownBalls.value).indexed) {
      runs += e.total;
      if (e.wicket.isNotEmpty) wkts++;
      if (e.legal && !(resumed && k == 0)) balls++;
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

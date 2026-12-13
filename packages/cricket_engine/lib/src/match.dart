import 'dart:math' as math;

import 'ai.dart';
import 'ball_model.dart';
import 'coaching.dart';
import 'data.dart';
import 'drs.dart';

/// The fielding side's call for one over.
class BowlingCall {
  final Player bowler;
  final FieldPreset field;

  /// A field placed fielder by fielder, used instead of [field] when set.
  final FieldSetup? custom;

  /// Line and length for the over.
  final BowlingPlan plan;
  const BowlingCall(this.bowler, [this.field = FieldPreset.balanced, this.custom, this.plan = BowlingPlan.stock]);
}

/// Extra rules and settings for a match. All off by default, so matches the computer simulates
/// (and the engine's calibration) stay as they were.
class MatchSetup {
  /// The pitch report and the weather count (overcast swing, dew, Test pitch wear), and rain can
  /// shorten a limited-overs chase under the rain rule.
  final bool weather;

  /// A tied limited-overs match goes to a super over.
  final bool superOver;

  /// Bowlers tire in long spells and can break down.
  final bool fitness;

  /// The toss winner chooses to bat or bowl (the human coach through [Match.decideToss]).
  final bool toss;

  /// Form of each player by id: above 1 in form, below 1 out of form.
  final Map<String, double> form;

  /// Players who cannot bowl in this match.
  final Set<String> injured;

  /// Wicket-chance lift for each team when it bowls (see [leadershipBonus]).
  final Map<String, double> leadership;

  /// Edge for each team (see [difficultyEdge]).
  final Map<String, double> edge;

  const MatchSetup({
    this.weather = false,
    this.superOver = false,
    this.fitness = false,
    this.toss = false,
    this.form = const {},
    this.injured = const {},
    this.leadership = const {},
    this.edge = const {},
  });

  /// Every rule on, as in your own matches.
  static const full = MatchSetup(weather: true, superOver: true, fitness: true, toss: true);

  MatchSetup copyWith({
    Map<String, double>? form,
    Set<String>? injured,
    Map<String, double>? leadership,
    Map<String, double>? edge,
    bool? toss,
  }) => MatchSetup(
    weather: weather,
    superOver: superOver,
    fitness: fitness,
    toss: toss ?? this.toss,
    form: form ?? this.form,
    injured: injured ?? this.injured,
    leadership: leadership ?? this.leadership,
    edge: edge ?? this.edge,
  );

  Map<String, dynamic> toJson() => {
    'w': weather,
    's': superOver,
    'f': fitness,
    't': toss,
    if (form.isNotEmpty) 'form': form,
    if (injured.isNotEmpty) 'inj': injured.toList(),
    if (leadership.isNotEmpty) 'lead': leadership,
    if (edge.isNotEmpty) 'edge': edge,
  };

  factory MatchSetup.fromJson(Map<String, dynamic> j) {
    Map<String, double> d(Object? m) =>
        ((m as Map?) ?? const {}).map((k, v) => MapEntry(k as String, (v as num).toDouble()));
    return MatchSetup(
      weather: j['w'] == true,
      superOver: j['s'] == true,
      fitness: j['f'] == true,
      toss: j['t'] == true,
      form: d(j['form']),
      injured: {...((j['inj'] as List?) ?? const []).cast<String>()},
      leadership: d(j['lead']),
      edge: d(j['edge']),
    );
  }
}

/// A coach answers once per over: the fielding side picks bowler and field,
/// the batting side picks aggression 1 (defend) to 5 (all-out attack).
abstract class Coach {
  const Coach();
  BowlingCall bowling(Match match, Innings inn);
  int batting(Match match, Innings inn);

  /// Tests only: asked after each over while this coach's side bats. True declares the innings closed.
  bool declares(Match match, Innings inn) => false;

  /// Tests only: asked when this coach's side leads by at least the follow-on margin.
  bool enforceFollowOn(Match match, int lead) => true;

  /// Asked when this coach's side wins the toss (with [MatchSetup.toss]). True bats first.
  bool tossBatFirst(Match match) => true;

  /// Instructions for this coach's batters for the next over (added to the aggression).
  Map<String, int> intents(Match match, Innings inn) => const {};
}

class BallEvent {
  final int innings, over, ball;
  final String bowler, batter;
  int runsBatter = 0;
  int extras = 0;
  String extraType = ''; // wide, noball, bye
  String wicket = ''; // '', bowled/caught/lbw/stumped, run out
  String playerOut = '';
  final bool freeHit;
  String text = '';

  /// Set when there was an appeal for lbw or caught behind in a match played with DRS.
  Review? review;

  /// The over's line and length ([BowlingPlan] index).
  int plan = 0;

  /// Where the ball pitched: [length] 0 (yorker) to 1 (bouncer); [line] -1 (down leg) to 1 (wide of off), 0 at the stumps.
  double length = 0.5, line = 0;

  /// Direction of the shot in radians, as the ground view and the wagon wheel draw it.
  double angle = 0;
  BallEvent(this.innings, this.over, this.ball, this.bowler, this.batter, this.freeHit);
  int get total => runsBatter + extras;
  bool get legal => extraType != 'wide' && extraType != 'noball';
}

class Innings {
  final int number;
  final String batting, bowling;
  final List<Player> order;

  /// Runs needed to win; the rain rule can revise it.
  int? target;

  /// Overs this innings may last when not the format's usual number (rain, super over).
  int? oversLimit;

  /// Wickets that end the innings (2 in a super over).
  int maxWickets = 10;
  int runs = 0, wickets = 0, legalBalls = 0;
  int striker = 0, nonStriker = 1, nextIn = 2;
  final Map<String, int> bowlerOvers = {}, batterRuns = {}, batterBalls = {}, bowlerRuns = {}, bowlerWkts = {};
  final Set<String> out = {};
  String? lastBowler;
  final Map<String, int> phaseRuns = {'powerplay': 0, 'middle': 0, 'death': 0};
  final List<BallEvent> events = [];
  bool freeHit = false;
  bool declared = false;

  /// Bowler id of each over in order.
  final List<String> overBowlers = [];

  /// Unsuccessful reviews used so far by each team in this innings.
  final Map<String, int> reviewsLost = {};
  Innings(this.number, this.batting, this.bowling, this.order, this.target);

  int get oversDone => legalBalls ~/ 6;
  String get overText => '${legalBalls ~/ 6}.${legalBalls % 6}';
  Player get strikerPlayer => order[striker];
  Player get nonStrikerPlayer => order[nonStriker];
}

class Match {
  final FormatRules rules;
  final String teamA, teamB;
  final Map<String, List<Player>> teams;
  final Map<String, Coach> coaches;
  final BallModel model;
  final math.Random rng;
  final List<Innings> innings = [];
  late final double pitchRuns, pitchWickets;
  late String batFirst, bowlFirst;
  String result = '';
  String? winner;
  bool finished = false;

  /// Teams whose declarations and follow-on choices come from [declare] and [decideFollowOn]
  /// (the human coach), never from their coach.
  final Set<String> manual;

  /// Overs a Test loses to weather and bad light (drawn once per match), 0 in limited overs.
  late final int lostOvers;

  /// Overs the whole match can last (Tests), 0 when only innings limits apply.
  int get scheduledOvers => rules.matchOvers == 0 ? 0 : rules.matchOvers - lostOvers;

  /// True while the side that leads after two Test innings must say whether to enforce the follow-on.
  bool pendingFollowOn = false;

  /// Umpires make mistakes and sides can review them (see [Review]). Off for matches the computer
  /// simulates, so their results stay as before.
  final bool drs;

  final MatchSetup setup;

  /// Random numbers for the extra rules, kept apart from [rng] so the ball-by-ball draws are the same.
  late final math.Random _extra;

  late final Weather weather;

  /// Showers are forecast (limited overs with [MatchSetup.weather]).
  bool showers = false;
  int? _rainOver;
  int _rainCut = 0;
  bool rainApplied = false;

  late final String tossWinner;

  /// True while the human coach, who won the toss, must choose to bat or bowl.
  bool pendingToss = false;

  /// Players who cannot bowl again in this match.
  final Set<String> injured = {};

  /// Things that happened between balls (rain, injuries, a super over), newest last.
  final List<String> news = [];

  _OverState? _ov;
  _Pending? _pending;

  /// An umpire's decision the human coach may review, mid-over. Answer with [resolveReview].
  Review? get pendingReview => _pending?.ev.review;

  /// Reviews a team has left in an innings.
  int reviewsLeft(Innings inn, String team) =>
      (rules.isTest ? 3 : (inn.oversLimit == 1 ? 1 : 2)) - (inn.reviewsLost[team] ?? 0);

  Match(
    String format,
    this.teamA,
    List<Player> xiA,
    this.teamB,
    List<Player> xiB,
    this.model, {
    int seed = 0,
    Coach? coachA,
    Coach? coachB,
    Set<String>? manual,
    this.drs = false,
    this.setup = const MatchSetup(),
  }) : rules = formats[format]!,
       teams = {teamA: xiA, teamB: xiB},
       coaches = {teamA: coachA ?? const AiCoach(), teamB: coachB ?? const AiCoach()},
       rng = math.Random(seed),
       manual = manual ?? const {} {
    // pitch and conditions: one draw per match (flat pitches score more, lose fewer wickets)
    final spread = model.pitchSpread;
    final z = _gauss();
    pitchRuns = math.exp(spread * z);
    pitchWickets = math.exp(-0.6 * spread * z + 0.5 * spread * _gauss());
    // toss: winner bats first in this version
    batFirst = rng.nextDouble() < 0.5 ? teamA : teamB;
    bowlFirst = batFirst == teamA ? teamB : teamA;
    // weather: about a third of Tests lose time, from a session to two days
    lostOvers = rules.isTest && rng.nextDouble() < 0.33 ? 30 + rng.nextInt(150) : 0;
    tossWinner = batFirst;
    innings.add(Innings(1, batFirst, bowlFirst, List.of(teams[batFirst]!), null));
    _extra = math.Random(seed * 7919 + 17);
    weather = setup.weather ? Weather.values[_extra.nextInt(3)] : Weather.sunny;
    if (setup.weather && !rules.isTest) {
      showers = _extra.nextDouble() < 0.3;
      final rains = _extra.nextDouble() < 0.6;
      final min = minimumOvers(rules);
      final at = min + _extra.nextInt(rules.overs - min - 2);
      final int room = rules.overs - (min > at + 1 ? min : at + 1);
      final cut = 1 + _extra.nextInt(math.max(1, room ~/ 2));
      if (showers && rains && room >= 1) {
        _rainOver = at;
        _rainCut = cut < room ? cut : room;
      }
    }
    for (final id in setup.injured) {
      injured.add(id);
    }
    if (setup.toss) {
      if (this.manual.contains(tossWinner)) {
        pendingToss = true;
      } else if (!coaches[tossWinner]!.tossBatFirst(this)) {
        _swapFirst();
      }
    }
  }

  void _swapFirst() {
    final t = batFirst;
    batFirst = bowlFirst;
    bowlFirst = t;
    innings[0] = Innings(1, batFirst, bowlFirst, List.of(teams[batFirst]!), null);
  }

  /// The human coach won the toss: true to bat first, false to bowl.
  void decideToss(bool bat) {
    if (!pendingToss) throw StateError('no toss to decide');
    pendingToss = false;
    if (!bat) _swapFirst();
  }

  /// "India won the toss and chose to bowl."
  String get tossLine {
    final chose = tossWinner == batFirst ? 'bat' : 'bowl';
    return pendingToss ? '$tossWinner won the toss.' : '$tossWinner won the toss and chose to $chose.';
  }

  /// The pitch as the groundsman describes it.
  String get pitchText => pitchReport(pitchRuns, pitchWickets);

  /// Overs this innings may last.
  int oversFor(Innings inn) => inn.oversLimit ?? rules.overs;

  /// Most overs one bowler may bowl in this innings: a fifth of the overs, rounded up.
  int capFor(Innings inn) =>
      rules.isTest || inn.oversLimit == null ? rules.bowlerCap : math.max(1, (inn.oversLimit! + 4) ~/ 5);

  String phaseFor(Innings inn, int over) => inn.oversLimit == 1 ? 'death' : rules.phaseOf(over);

  /// Which over of their current spell the bowler would bowl next (1 for a fresh spell).
  int spellOverFor(Innings inn, String id) {
    var k = 1;
    for (var i = inn.overBowlers.length - 2; i >= 0 && inn.overBowlers[i] == id; i -= 2) {
      k++;
    }
    return inn.overBowlers.isNotEmpty && inn.overBowlers.last == id ? 1 : k;
  }

  /// Fielders allowed out deep in the next over.
  int maxDeepNow(Innings inn) => maxDeepFielders(rules, inn.oversDone, inningsOvers: inn.oversLimit == 1 ? 1 : null);

  /// The three best batters for a super over.
  List<Player> superOverOrder(String team) {
    final xi = List.of(teams[team]!)
      ..sort((a, b) => b.batValue(rules.wicketCost).compareTo(a.batValue(rules.wicketCost)));
    return xi.take(3).toList();
  }

  double _gauss() {
    // Box-Muller
    final u1 = 1 - rng.nextDouble();
    final u2 = rng.nextDouble();
    return math.sqrt(-2 * math.log(u1)) * math.cos(2 * math.pi * u2);
  }

  Innings get current => innings.last;

  String other(String team) => team == teamA ? teamB : teamA;

  /// Runs a team has scored over all its innings.
  int runsOf(String team) => innings.where((i) => i.batting == team).fold(0, (a, i) => a + i.runs);

  /// Legal balls bowled in the whole match.
  int get matchBalls => innings.fold(0, (a, i) => a + i.legalBalls);

  /// Legal balls left in the match (Tests), or a large number when only innings limits apply.
  int get matchBallsLeft => scheduledOvers == 0 ? 1 << 30 : scheduledOvers * 6 - matchBalls;

  /// Day of a Test (1 to 5) and overs bowled that day.
  /// Lost overs are spread over the days, so a rain-hit Test still ends on day 5.
  int get day => rules.oversPerDay == 0 ? 1 : math.min(5, _clockOvers ~/ rules.oversPerDay + 1);
  int get dayOvers =>
      rules.oversPerDay == 0 ? 0 : math.min(rules.oversPerDay, _clockOvers - (day - 1) * rules.oversPerDay);
  int get _clockOvers => scheduledOvers == 0 ? 0 : (matchBalls ~/ 6) * rules.matchOvers ~/ scheduledOvers;

  /// Lead of the side that batted first after two Test innings (used for the follow-on).
  int get firstInningsLead => innings.length < 2 ? 0 : innings[0].runs - innings[1].runs;

  bool allOut(Innings inn) => inn.wickets >= math.min(inn.maxWickets, inn.order.length - 1);

  // -- laws

  /// Returns an error message when the call breaks the laws, else null.
  String? checkCall(Innings inn, BowlingCall call, int aggression) {
    if (!teams[inn.bowling]!.any((p) => p.id == call.bowler.id)) return 'That bowler is not in the fielding XI.';
    if (call.bowler.id == inn.lastBowler) return 'A bowler cannot bowl two overs in a row.';
    if ((inn.bowlerOvers[call.bowler.id] ?? 0) >= capFor(inn)) {
      return 'That bowler has used all ${capFor(inn)} overs.';
    }
    if (injured.contains(call.bowler.id) && legalBowlers(inn).isNotEmpty) {
      return '${call.bowler.name} is injured and cannot bowl.';
    }
    if (call.custom != null) {
      final e = checkField(call.custom!, rules, inn.oversDone, inningsOvers: inn.oversLimit == 1 ? 1 : null);
      if (e != null) return e;
    }
    if (!aggressionEffect.containsKey(aggression)) return 'Aggression must be 1 to 5.';
    return null;
  }

  /// Bowlers allowed to bowl the next over (injured bowlers only if nobody else can).
  List<Player> legalBowlers(Innings inn) {
    final ok = teams[inn.bowling]!
        .where((p) => p.id != inn.lastBowler && (inn.bowlerOvers[p.id] ?? 0) < capFor(inn))
        .toList();
    final fit = ok.where((p) => !injured.contains(p.id)).toList();
    return fit.isEmpty ? ok : fit;
  }

  bool inningsOver(Innings inn) {
    if (allOut(inn) || inn.declared) return true;
    if (inn.legalBalls >= oversFor(inn) * 6) return true;
    if (scheduledOvers > 0 && matchBalls >= scheduledOvers * 6) return true;
    return inn.target != null && inn.runs >= inn.target!;
  }

  /// Declares the batting side's innings closed (Tests only, between overs). Returns an error or null.
  String? declare() {
    if (!rules.isTest) return 'Only Tests have declarations.';
    if (finished || pendingFollowOn) return 'Nothing to declare now.';
    final inn = current;
    if (inn.number == 4) return 'The side chasing cannot declare.';
    inn.declared = true;
    _advance();
    return null;
  }

  /// The leading side's answer when [pendingFollowOn] is true.
  void decideFollowOn(bool enforce) {
    if (!pendingFollowOn) throw StateError('no follow-on to decide');
    pendingFollowOn = false;
    _startThird(enforce);
  }

  // -- play

  /// Plays the next over with the coaches' calls, or with [call] / [aggression] when given
  /// (the human coach's choices). Returns the events of the over.
  ///
  /// With [drs], the over stops early when an umpire's decision goes against a [manual] side that
  /// has reviews left: [pendingReview] is set and [resolveReview] plays the rest of the over.
  /// [autoReview] lets the computer coach make that choice instead.
  List<BallEvent> playOver({BowlingCall? call, int? aggression, Map<String, int>? intents, bool autoReview = false}) {
    if (finished) throw StateError('match is over');
    if (pendingToss) throw StateError('decide the toss first');
    if (pendingFollowOn) throw StateError('decide the follow-on first');
    if (_pending != null) throw StateError('decide the review first');
    final inn = current;
    final c = call ?? coaches[inn.bowling]!.bowling(this, inn);
    final a = aggression ?? coaches[inn.batting]!.batting(this, inn);
    final err = checkCall(inn, c, a);
    if (err != null) throw ArgumentError(err);
    final over = inn.oversDone;
    final fieldMult = c.custom == null ? (1.0, 1.0) : customFieldEffect(c.custom!);
    _ov = _OverState(
      c,
      a,
      phaseFor(inn, over),
      over,
      autoReview,
      intents ?? coaches[inn.batting]!.intents(this, inn),
      spellOverFor(inn, c.bowler.id),
      fieldMult,
    );
    return _runOver(inn.events.length);
  }

  /// The human coach's answer to [pendingReview]. Returns the rest of the over (not the reviewed ball).
  List<BallEvent> resolveReview(bool review) {
    final p = _pending;
    if (p == null) throw StateError('no review to decide');
    _pending = null;
    _finalise(p.inn, p.ev, p.bowler, p.batter, review);
    return _runOver(p.inn.events.indexOf(p.ev) + 1);
  }

  List<BallEvent> _runOver(int from) {
    final s = _ov!;
    final inn = current;
    while (s.legal < 6 && !inningsOver(inn)) {
      final ev = _bowlBall(inn, s, s.legal + 1);
      inn.events.add(ev);
      if (ev.legal) {
        s.legal++;
        inn.legalBalls++;
      }
      if (_pending != null) return inn.events.sublist(from);
    }
    _ov = null;
    if (setup.fitness && !inningsOver(inn) && _extra.nextDouble() < injuryChance(rules, s.spellOver)) {
      injured.add(s.c.bowler.id);
      final line = '${s.c.bowler.name} has a side strain and will not bowl again in this match.';
      news.add(line);
      if (inn.events.isNotEmpty) inn.events.last.text += ' $line';
    }
    inn.bowlerOvers[s.c.bowler.id] = (inn.bowlerOvers[s.c.bowler.id] ?? 0) + 1;
    inn.lastBowler = s.c.bowler.id;
    inn.overBowlers.add(s.c.bowler.id);
    if (s.legal == 6) {
      final t = inn.striker;
      inn.striker = inn.nonStriker;
      inn.nonStriker = t;
    }
    if (rules.isTest &&
        !inningsOver(inn) &&
        !manual.contains(inn.batting) &&
        inn.number < 4 &&
        coaches[inn.batting]!.declares(this, inn)) {
      inn.declared = true;
    }
    _maybeRain(inn);
    _advance();
    return inn.events.sublist(from);
  }

  /// Rain in a limited-overs chase: overs are lost and the target is revised (see [rainTarget]).
  void _maybeRain(Innings inn) {
    final at = _rainOver;
    if (at == null || rainApplied || inn.number != 2 || inn.oversDone != at || inningsOver(inn)) return;
    rainApplied = true;
    final to = rules.overs - _rainCut;
    inn.target = rainTarget(innings[0].runs, rules.overs, inn.oversDone, inn.wickets, rules.overs, to);
    inn.oversLimit = to;
    news.add(
      'Rain stops play after ${inn.oversDone} overs and $_rainCut over${_rainCut == 1 ? ' is' : 's are'} lost. '
      '${inn.batting} now need ${inn.target} from $to overs (rain rule).',
    );
  }

  /// Puts a batter who has not batted yet in next (a nightwatchman, or a change of order).
  String? setNextBatter(String id) {
    final inn = current;
    if (finished || _pending != null || _ov != null) return 'Not now.';
    final i = inn.order.indexWhere((p) => p.id == id);
    if (i < 0) return 'That player is not in the batting side.';
    if (i < inn.nextIn) return 'That player has already batted.';
    final p = inn.order.removeAt(i);
    inn.order.insert(inn.nextIn, p);
    return null;
  }

  void _advance() {
    final inn = current;
    if (!inningsOver(inn)) return;
    if (rules.isTest) return _advanceTest(inn);
    if (inn.number == 1) {
      innings.add(Innings(2, bowlFirst, batFirst, List.of(teams[bowlFirst]!), inn.runs + 1));
      return;
    }
    if (inn.number.isOdd) {
      // the first half of a super over: the other side needs one more
      final next = Innings(inn.number + 1, inn.bowling, inn.batting, superOverOrder(inn.bowling), inn.runs + 1)
        ..oversLimit = 1
        ..maxWickets = 2;
      innings.add(next);
      return;
    }
    final chaser = inn.batting, setter = inn.bowling;
    final target = inn.target!;
    final main = inn.number == 2;
    final rain = main && rainApplied ? ' (rain rule)' : '';
    if (inn.runs >= target) {
      return _finish(
        chaser,
        main ? '$chaser won by ${_plural(10 - inn.wickets, 'wicket')}$rain' : 'Match tied. $chaser won the super over',
      );
    }
    if (inn.runs == target - 1) {
      if (setup.superOver && inn.number < 6) {
        news.add('Scores level! A super over decides it: $chaser bat first.');
        innings.add(
          Innings(inn.number + 1, chaser, setter, superOverOrder(chaser), null)
            ..oversLimit = 1
            ..maxWickets = 2,
        );
        return;
      }
      return _finish(null, main ? 'Match tied$rain' : 'Match tied, and the super overs were tied too');
    }
    _finish(
      setter,
      main ? '$setter won by ${_plural(target - 1 - inn.runs, 'run')}$rain' : 'Match tied. $setter won the super over',
    );
  }

  void _finish(String? win, String text) {
    finished = true;
    winner = win;
    result = text;
  }

  static String _plural(int n, String w) => '$n $w${n == 1 ? '' : 's'}';

  bool get _outOfTime => scheduledOvers > 0 && matchBalls >= scheduledOvers * 6;

  void _advanceTest(Innings inn) {
    final bat = inn.batting, bowl = inn.bowling;
    switch (inn.number) {
      case 1:
        if (_outOfTime) return _finish(null, 'Match drawn');
        innings.add(Innings(2, bowl, bat, List.of(teams[bowl]!), null));
      case 2:
        if (_outOfTime) return _finish(null, 'Match drawn');
        final lead = firstInningsLead;
        if (lead >= rules.followOnMargin) {
          if (manual.contains(batFirst)) {
            pendingFollowOn = true;
            return;
          }
          return _startThird(coaches[batFirst]!.enforceFollowOn(this, lead));
        }
        _startThird(false);
      case 3:
        final behind = runsOf(bowl) - runsOf(bat);
        if (behind > 0 && (allOut(inn) || inn.declared)) {
          return _finish(bowl, '$bowl won by an innings and ${_plural(behind, 'run')}');
        }
        if (_outOfTime) return _finish(null, 'Match drawn');
        innings.add(Innings(4, bowl, bat, List.of(teams[bowl]!), runsOf(bat) - runsOf(bowl) + 1));
      default:
        final target = inn.target!;
        if (inn.runs >= target) return _finish(bat, '$bat won by ${_plural(10 - inn.wickets, 'wicket')}');
        if (allOut(inn)) {
          if (inn.runs == target - 1) return _finish(null, 'Match tied');
          return _finish(bowl, '$bowl won by ${_plural(target - 1 - inn.runs, 'run')}');
        }
        _finish(null, 'Match drawn');
    }
  }

  void _startThird(bool followOn) {
    final bat = followOn ? bowlFirst : batFirst;
    innings.add(Innings(3, bat, other(bat), List.of(teams[bat]!), null));
  }

  /// Plays to the end with the coaches' calls.
  Match playAll() {
    while (!finished) {
      if (pendingToss) decideToss(coaches[tossWinner]!.tossBatFirst(this));
      if (pendingFollowOn) decideFollowOn(coaches[batFirst]!.enforceFollowOn(this, firstInningsLead));
      playOver(autoReview: true);
    }
    return this;
  }

  /// Multipliers on (wicket chance, runs) from everything beyond the ball model's own inputs:
  /// a placed field, line and length, fatigue, form, weather, captaincy and difficulty.
  (double, double) _extraEffect(Innings inn, _OverState s, Player batter, Player bowler) {
    var (w, r) = s.fieldMult;
    final (pw, pr) = planEffect(s.c.plan, s.ph, batter);
    w *= pw;
    r *= pr;
    if (setup.fitness) {
      final (fw, fr) = fatigueEffect(rules, s.spellOver);
      w *= fw;
      r *= fr;
    }
    final fb = setup.form[batter.id] ?? 1.0, fo = setup.form[bowler.id] ?? 1.0;
    r *= fb / fo;
    w *= fo / fb;
    if (setup.weather) {
      if (weather == Weather.overcast && s.ph == 'powerplay') w *= 1.08;
      if (weather == Weather.humid && !rules.isTest && inn.number >= 2) {
        w *= 0.95;
        r *= 1.04;
      }
      if (rules.isTest) {
        w *= 1 + 0.03 * (day - 1);
        r *= 1 - 0.02 * (day - 1);
      }
    }
    w *= setup.leadership[inn.bowling] ?? 1.0;
    final eb = setup.edge[inn.batting] ?? 0, ef = setup.edge[inn.bowling] ?? 0;
    r *= (1 + eb) * (1 - ef);
    w *= (1 - eb) * (1 + ef);
    return (w, r);
  }

  BallEvent _bowlBall(Innings inn, _OverState s, int ballNo) {
    final call = s.c;
    final ph = s.ph;
    final bowler = call.bowler;
    final batter = inn.order[inn.striker];
    final aggression = (s.a + (s.intents[batter.id] ?? 0)).clamp(1, 5);
    final freeHit = inn.freeHit;
    final ev = BallEvent(inn.number, s.over, ballNo, bowler.name, batter.name, freeHit);
    _place(inn, ev, call.plan);
    final ex = model.extras(ph);
    final wideP = ex.widePerBall * planWideFactor(call.plan);
    final u = rng.nextDouble();
    if (u < wideP) {
      ev.extras = 1;
      ev.extraType = 'wide';
      ev.line = hashRand(inn.events.length, inn.number) < 0.6 ? 1.0 : -1.0;
      _addRuns(inn, ev, ph, bowler);
      ev.text =
          '${bowler.name} to ${batter.name}, ${_pick(ev, const ['wide.', 'too wide, called a wide.', 'strays down the leg side, wide.'])}';
      return ev; // a free hit carries over a wide
    }
    final noBall = u < wideP + ex.noballPerBall;
    final probs = model.probabilities(
      ph,
      batter,
      bowler,
      aggression,
      call.custom != null ? FieldPreset.balanced : call.field,
      freeHit || noBall,
      (pitchRuns, pitchWickets),
      (inn.number, inn.wickets),
      extra: _extraEffect(inn, s, batter, bowler),
    );
    var outcome = _draw(probs);
    inn.freeHit = false;
    if (noBall) {
      ev.extras = 1;
      ev.extraType = 'noball';
      inn.freeHit = true; // next delivery is a free hit
      if (outcome < 0) outcome = 0;
    }
    if (outcome == _wicket) {
      const kinds = ['bowled', 'caught', 'caught', 'caught', 'lbw', 'stumped'];
      final kind = kinds[rng.nextInt(kinds.length)];
      if (drs && !noBall && !freeHit && (kind == 'lbw' || (kind == 'caught' && rng.nextDouble() < 0.35))) {
        _countBall(inn, batter);
        return _appeal(inn, ev, kind == 'lbw' ? 'lbw' : 'caught behind', true, bowler, batter);
      }
      ev.wicket = kind;
      ev.playerOut = batter.name;
      inn.bowlerWkts[bowler.id] = (inn.bowlerWkts[bowler.id] ?? 0) + 1;
      _countBall(inn, batter);
      _dismiss(inn, inn.striker);
      ev.text = '${bowler.name} to ${batter.name}, OUT, ${_outText(ev)}${_bowlerMilestone(inn, bowler)}';
    } else if (outcome == _runOut) {
      ev.wicket = 'run out';
      final idx = rng.nextDouble() < 0.5 ? inn.striker : inn.nonStriker;
      ev.playerOut = inn.order[idx].name;
      _countBall(inn, batter);
      _dismiss(inn, idx);
      ev.text = '${bowler.name} to ${batter.name}, ${ev.playerOut} is run out!';
    } else {
      final runs = outcome;
      if (runs == 0 && !noBall && rng.nextDouble() < ex.byeRunsPerBall / math.max(1e-6, probs.runs[0]!)) {
        ev.extras = 1;
        ev.extraType = 'bye';
      }
      ev.runsBatter = runs;
      _countBall(inn, batter);
      final before = inn.batterRuns[batter.id] ?? 0;
      inn.batterRuns[batter.id] = before + runs;
      _addRuns(inn, ev, ph, bowler);
      if ((runs + (ev.extraType == 'bye' ? 1 : 0)).isOdd) {
        final t = inn.striker;
        inn.striker = inn.nonStriker;
        inn.nonStriker = t;
      }
      ev.text = _describe(bowler, batter, ev);
      for (final m in const [50, 100, 150, 200]) {
        if (before < m && before + runs >= m) {
          ev.text += m == 50 ? ' Fifty for ${batter.name}!' : ' $m for ${batter.name}!';
        }
      }
      if (drs &&
          runs == 0 &&
          !noBall &&
          !freeHit &&
          ev.extraType.isEmpty &&
          rng.nextDouble() < (rules.isTest ? 0.012 : 0.025)) {
        return _appeal(inn, ev, rng.nextDouble() < 0.7 ? 'lbw' : 'caught behind', false, bowler, batter);
      }
    }
    if (freeHit) ev.text += ' (free hit)';
    return ev;
  }

  /// An appeal on a ball already counted as a dot: the umpire decides, then maybe a review.
  /// Tests have about 400 dot balls an innings, so appeals there are rarer and wrong outs fewer,
  /// which keeps DRS from lowering Test scores (calibrated over 600 Tests).
  BallEvent _appeal(Innings inn, BallEvent ev, String kind, bool trulyOut, Player bowler, Player batter) {
    final u1 = rng.nextDouble(), u2 = rng.nextDouble(), u3 = rng.nextDouble(), u4 = rng.nextDouble();
    final umpireOut = trulyOut ? u1 >= (kind == 'lbw' ? 0.12 : 0.10) : u1 < (rules.isTest ? 0.15 : 0.25);
    final wrong = umpireOut != trulyOut;
    final r = Review(
      kind,
      trulyOut,
      umpireOut,
      kind == 'lbw' && u2 < 0.25,
      wrong ? u3 < 0.7 : u3 < 0.2,
      u4,
      inn.batting,
      inn.bowling,
    );
    ev.review = r;
    final canReview = reviewsLeft(inn, r.challenger) > 0;
    if (canReview && manual.contains(r.challenger) && !(_ov?.auto ?? false)) {
      ev.text = '${bowler.name} to ${batter.name}, ${_call(r)}. Review?';
      _pending = _Pending(inn, ev, bowler, batter);
      return ev;
    }
    _finalise(inn, ev, bowler, batter, canReview && r.aiWouldReview);
    return ev;
  }

  static String _call(Review r) => r.umpireOut ? 'given out ${r.kind}' : 'appeal for ${r.kind} turned down';

  void _finalise(Innings inn, BallEvent ev, Player bowler, Player batter, bool review) {
    final r = ev.review!;
    if (review) r.reviewedBy = r.challenger;
    if (r.reviewLost) inn.reviewsLost[r.challenger] = (inn.reviewsLost[r.challenger] ?? 0) + 1;
    r.resolved = true;
    final lead = '${bowler.name} to ${batter.name}, ';
    if (r.finalOut) {
      ev.wicket = r.kind == 'lbw' ? 'lbw' : 'caught';
      ev.playerOut = batter.name;
      inn.bowlerWkts[bowler.id] = (inn.bowlerWkts[bowler.id] ?? 0) + 1;
      _dismiss(inn, inn.order.indexWhere((p) => p.id == batter.id));
    }
    final milestone = r.finalOut ? _bowlerMilestone(inn, bowler) : '';
    if (!review) {
      ev.text = r.finalOut ? '${lead}OUT, ${r.kind}!$milestone' : '${lead}appeal for ${r.kind}, not out.';
      return;
    }
    final how = r.umpiresCall ? ", umpire's call" : (r.overturned ? ', decision overturned' : '');
    ev.text = '$lead${_call(r)}. ${r.reviewedBy} review: ${r.finalOut ? 'OUT' : 'NOT OUT'}$how.$milestone';
  }

  static const _wicket = -1, _runOut = -2;

  int _draw(BallProbs p) {
    final u = rng.nextDouble();
    var acc = 0.0;
    for (final r in runOutcomes) {
      acc += p.runs[r]!;
      if (u < acc) return r;
    }
    acc += p.wicket;
    if (u < acc) return _wicket;
    acc += p.runOut;
    if (u < acc) return _runOut;
    return 0;
  }

  void _countBall(Innings inn, Player batter) => inn.batterBalls[batter.id] = (inn.batterBalls[batter.id] ?? 0) + 1;

  void _addRuns(Innings inn, BallEvent ev, String ph, Player bowler) {
    inn.runs += ev.total;
    inn.phaseRuns[ph] = inn.phaseRuns[ph]! + ev.total;
    final charged = ev.extraType == 'bye' ? ev.runsBatter : ev.total;
    inn.bowlerRuns[bowler.id] = (inn.bowlerRuns[bowler.id] ?? 0) + charged;
  }

  void _dismiss(Innings inn, int idx) {
    inn.out.add(inn.order[idx].id);
    inn.wickets++;
    if (inn.nextIn < inn.order.length && inn.wickets < 10) {
      if (idx == inn.striker) {
        inn.striker = inn.nextIn;
      } else {
        inn.nonStriker = inn.nextIn;
      }
      inn.nextIn++;
    }
  }

  /// Where the ball pitched and where the shot went (see [BallEvent.length], [BallEvent.angle]).
  /// These come from the ball's place in the match, not from [rng], so results are unchanged.
  static void _place(Innings inn, BallEvent ev, BowlingPlan plan) {
    final k = inn.number * 100000 + inn.events.length;
    final h1 = hashRand(k, 5), h2 = hashRand(k, 6);
    ev.plan = plan.index;
    final (len, line) = switch (plan) {
      BowlingPlan.yorkers => (0.02 + 0.15 * h1, -0.2 + 0.4 * h2),
      BowlingPlan.bouncers => (0.80 + 0.18 * h1, -0.3 + 0.6 * h2),
      BowlingPlan.wide => (0.35 + 0.25 * h1, 0.55 + 0.4 * h2),
      BowlingPlan.stumps => (0.30 + 0.30 * h1, -0.15 + 0.3 * h2),
      BowlingPlan.stock => (0.30 + 0.35 * h1, -0.2 + 0.55 * h2),
    };
    ev.length = len;
    ev.line = line;
    ev.angle = hashRand(ev.innings * 1000 + ev.over * 10 + ev.ball, 1) * 2 * math.pi;
  }

  static String _pick(BallEvent ev, List<String> lines) =>
      lines[(hashRand(ev.innings * 1000 + ev.over * 10 + ev.ball, 7) * lines.length).floor() % lines.length];

  static String _outText(BallEvent ev) => switch (ev.wicket) {
    'bowled' => _pick(ev, const ['bowled!', 'bowled him, the stumps are a mess!', 'through the gate, bowled!']),
    'lbw' => _pick(ev, const ['lbw!', 'trapped in front, lbw!']),
    'stumped' => _pick(ev, const ['stumped!', 'down the track and stumped!']),
    _ => _pick(ev, const ['caught!', 'top-edged and caught!', 'edged and taken, caught!', 'holed out, caught!']),
  };

  /// "Five wickets for X!" or a hat-trick, after a bowler's wicket.
  String _bowlerMilestone(Innings inn, Player bowler) {
    final w = inn.bowlerWkts[bowler.id] ?? 0;
    final mine = inn.events.where((e) => e.bowler == bowler.name && e.legal).toList();
    final last3 = mine.length >= 2 ? [...mine.sublist(mine.length - 2)] : <BallEvent>[];
    final hat = last3.length == 2 && last3.every((e) => e.wicket.isNotEmpty && e.wicket != 'run out');
    if (hat) return ' HAT-TRICK for ${bowler.name}!';
    if (w == 5) return ' Five wickets for ${bowler.name}!';
    return '';
  }

  static String _describe(Player bowler, Player batter, BallEvent ev) {
    final lead = '${bowler.name} to ${batter.name}, ';
    if (ev.extraType == 'bye') return '${lead}beaten, and they run a bye.';
    if (ev.extraType == 'noball') return '${lead}no-ball! ${ev.runsBatter} off the bat.';
    final plan = BowlingPlan.values[ev.plan];
    final lines = switch (ev.runsBatter) {
      0 => switch (plan) {
        BowlingPlan.yorkers => ['dug out the yorker, no run.', 'right in the blockhole, dot ball.'],
        BowlingPlan.bouncers => ['short one, ducks under it.', 'bouncer, sways out of the way.'],
        BowlingPlan.wide => ['outside off, left alone.', 'shapes away, no stroke offered.'],
        _ => ['defended, no run.', 'beaten outside off!', 'straight to the fielder, no run.', 'solid in defence.'],
      },
      1 => ['worked away for a single.', 'pushed into the off side, one run.', 'tucked off the pads for one.'],
      2 => ['into the gap, they come back for two.', 'driven, and they hustle back for a second.'],
      3 => ['chased down short of the rope, three runs.', 'great running, three.'],
      4 => switch (plan) {
        BowlingPlan.bouncers => ['FOUR, pulled away with force!'],
        BowlingPlan.yorkers => ['FOUR, a low full toss and it is punished!'],
        _ => ['FOUR, raced away to the boundary.', 'FOUR, driven through the covers!', 'FOUR, flicked fine.'],
      },
      _ => ['SIX, cleared the rope!', 'SIX, launched into the stands!', 'SIX, all the way!'],
    };
    return lead + _pick(ev, lines);
  }

  String scorecard() {
    final b = StringBuffer();
    for (final inn in innings) {
      b.writeln('${inn.batting} ${inn.runs}/${inn.wickets}${inn.declared ? 'd' : ''} (${inn.overText} ov)');
      for (final p in inn.order) {
        if (inn.batterBalls.containsKey(p.id) || inn.out.contains(p.id)) {
          final flag = inn.out.contains(p.id) ? ' ' : '*';
          b.writeln(
            '  ${p.name.padRight(22)} ${(inn.batterRuns[p.id] ?? 0).toString().padLeft(4)}$flag '
            '(${inn.batterBalls[p.id] ?? 0})',
          );
        }
      }
      for (final p in teams[inn.bowling]!) {
        if (inn.bowlerOvers.containsKey(p.id)) {
          b.writeln(
            '  bowl ${p.name.padRight(17)} ${inn.bowlerOvers[p.id]}-${inn.bowlerRuns[p.id] ?? 0}-'
            '${inn.bowlerWkts[p.id] ?? 0}',
          );
        }
      }
    }
    b.write(result);
    return b.toString();
  }
}

class _OverState {
  final BowlingCall c;
  final int a;
  final String ph;
  final int over;
  final bool auto;
  final Map<String, int> intents;
  final int spellOver;
  final (double, double) fieldMult;
  int legal = 0;
  _OverState(this.c, this.a, this.ph, this.over, this.auto, this.intents, this.spellOver, this.fieldMult);
}

class _Pending {
  final Innings inn;
  final BallEvent ev;
  final Player bowler, batter;
  _Pending(this.inn, this.ev, this.bowler, this.batter);
}

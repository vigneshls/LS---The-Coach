import 'dart:math' as math;

import 'ai.dart';
import 'ball_model.dart';
import 'data.dart';
import 'drs.dart';

/// The fielding side's call for one over.
class BowlingCall {
  final Player bowler;
  final FieldPreset field;
  const BowlingCall(this.bowler, [this.field = FieldPreset.balanced]);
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
  BallEvent(this.innings, this.over, this.ball, this.bowler, this.batter, this.freeHit);
  int get total => runsBatter + extras;
  bool get legal => extraType != 'wide' && extraType != 'noball';
}

class Innings {
  final int number;
  final String batting, bowling;
  final List<Player> order;
  final int? target;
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
  late final String batFirst, bowlFirst;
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

  _OverState? _ov;
  _Pending? _pending;

  /// An umpire's decision the human coach may review, mid-over. Answer with [resolveReview].
  Review? get pendingReview => _pending?.ev.review;

  /// Reviews a team has left in an innings.
  int reviewsLeft(Innings inn, String team) => (rules.isTest ? 3 : 2) - (inn.reviewsLost[team] ?? 0);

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
    innings.add(Innings(1, batFirst, bowlFirst, List.of(teams[batFirst]!), null));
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

  bool allOut(Innings inn) => inn.wickets >= math.min(10, inn.order.length - 1);

  // -- laws

  /// Returns an error message when the call breaks the laws, else null.
  String? checkCall(Innings inn, BowlingCall call, int aggression) {
    if (!teams[inn.bowling]!.any((p) => p.id == call.bowler.id)) return 'That bowler is not in the fielding XI.';
    if (call.bowler.id == inn.lastBowler) return 'A bowler cannot bowl two overs in a row.';
    if ((inn.bowlerOvers[call.bowler.id] ?? 0) >= rules.bowlerCap) {
      return 'That bowler has used all ${rules.bowlerCap} overs.';
    }
    if (!aggressionEffect.containsKey(aggression)) return 'Aggression must be 1 to 5.';
    return null;
  }

  /// Bowlers allowed to bowl the next over.
  List<Player> legalBowlers(Innings inn) => teams[inn.bowling]!
      .where((p) => p.id != inn.lastBowler && (inn.bowlerOvers[p.id] ?? 0) < rules.bowlerCap)
      .toList();

  bool inningsOver(Innings inn) {
    if (allOut(inn) || inn.declared) return true;
    if (inn.legalBalls >= rules.overs * 6) return true;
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
  List<BallEvent> playOver({BowlingCall? call, int? aggression, bool autoReview = false}) {
    if (finished) throw StateError('match is over');
    if (pendingFollowOn) throw StateError('decide the follow-on first');
    if (_pending != null) throw StateError('decide the review first');
    final inn = current;
    final c = call ?? coaches[inn.bowling]!.bowling(this, inn);
    final a = aggression ?? coaches[inn.batting]!.batting(this, inn);
    final err = checkCall(inn, c, a);
    if (err != null) throw ArgumentError(err);
    final over = inn.oversDone;
    _ov = _OverState(c, a, rules.phaseOf(over), over, autoReview);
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
      final ev = _bowlBall(inn, s.c, s.a, s.ph, s.over, s.legal + 1);
      inn.events.add(ev);
      if (ev.legal) {
        s.legal++;
        inn.legalBalls++;
      }
      if (_pending != null) return inn.events.sublist(from);
    }
    _ov = null;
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
    _advance();
    return inn.events.sublist(from);
  }

  void _advance() {
    final inn = current;
    if (!inningsOver(inn)) return;
    if (rules.isTest) return _advanceTest(inn);
    if (inn.number == 1) {
      innings.add(Innings(2, bowlFirst, batFirst, List.of(teams[bowlFirst]!), inn.runs + 1));
      return;
    }
    finished = true;
    final first = innings[0];
    if (inn.runs >= inn.target!) {
      winner = bowlFirst;
      final left = 10 - inn.wickets;
      result = '$bowlFirst won by $left wicket${left == 1 ? '' : 's'}';
    } else if (inn.runs == first.runs) {
      winner = null;
      result = 'Match tied';
    } else {
      winner = batFirst;
      final by = first.runs - inn.runs;
      result = '$batFirst won by $by run${by == 1 ? '' : 's'}';
    }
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
      if (pendingFollowOn) decideFollowOn(coaches[batFirst]!.enforceFollowOn(this, firstInningsLead));
      playOver(autoReview: true);
    }
    return this;
  }

  BallEvent _bowlBall(Innings inn, BowlingCall call, int aggression, String ph, int over, int ballNo) {
    final bowler = call.bowler;
    final batter = inn.order[inn.striker];
    final freeHit = inn.freeHit;
    final ev = BallEvent(inn.number, over, ballNo, bowler.name, batter.name, freeHit);
    final ex = model.extras(ph);
    final u = rng.nextDouble();
    if (u < ex.widePerBall) {
      ev.extras = 1;
      ev.extraType = 'wide';
      _addRuns(inn, ev, ph, bowler);
      ev.text = '${bowler.name} to ${batter.name}, wide.';
      return ev; // a free hit carries over a wide
    }
    final noBall = u < ex.widePerBall + ex.noballPerBall;
    final probs = model.probabilities(
      ph,
      batter,
      bowler,
      aggression,
      call.field,
      freeHit || noBall,
      (pitchRuns, pitchWickets),
      (inn.number, inn.wickets),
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
      ev.text = '${bowler.name} to ${batter.name}, OUT, ${ev.wicket}!';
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
      inn.batterRuns[batter.id] = (inn.batterRuns[batter.id] ?? 0) + runs;
      _addRuns(inn, ev, ph, bowler);
      if ((runs + (ev.extraType == 'bye' ? 1 : 0)).isOdd) {
        final t = inn.striker;
        inn.striker = inn.nonStriker;
        inn.nonStriker = t;
      }
      ev.text = _describe(bowler, batter, ev);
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
    if (!review) {
      ev.text = r.finalOut ? '${lead}OUT, ${r.kind}!' : '${lead}appeal for ${r.kind}, not out.';
      return;
    }
    final how = r.umpiresCall ? ", umpire's call" : (r.overturned ? ', decision overturned' : '');
    ev.text = '$lead${_call(r)}. ${r.reviewedBy} review: ${r.finalOut ? 'OUT' : 'NOT OUT'}$how.';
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

  static String _describe(Player bowler, Player batter, BallEvent ev) {
    final lead = '${bowler.name} to ${batter.name}, ';
    if (ev.extraType == 'bye') return '${lead}beaten, and they run a bye.';
    if (ev.extraType == 'noball') return '${lead}no-ball! ${ev.runsBatter} off the bat.';
    return lead +
        const {
          0: 'defended, no run.',
          1: 'worked away for a single.',
          2: 'into the gap, they come back for two.',
          3: 'chased down short of the rope, three runs.',
          4: 'FOUR, raced away to the boundary.',
          6: 'SIX, cleared the rope!',
        }[ev.runsBatter]!;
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
  int legal = 0;
  _OverState(this.c, this.a, this.ph, this.over, this.auto);
}

class _Pending {
  final Innings inn;
  final BallEvent ev;
  final Player bowler, batter;
  _Pending(this.inn, this.ev, this.bowler, this.batter);
}

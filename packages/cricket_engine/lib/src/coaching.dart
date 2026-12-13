/// Coaching tools beyond bowler, field preset and aggression: fielders placed one by one, line and
/// length plans, batter instructions, match conditions, the rain rule, fatigue and difficulty.
///
/// The numbers here are game design choices, not measured from real matches, except where a
/// comment names a law or playing condition.
library;

import 'dart:math' as math;

import 'data.dart';

// -- fielders placed one by one

enum Zone { slip, close, ring, deep }

/// A fielding position. World units match the ground view: the ground is a circle of radius 171
/// centred on (180, 180); the striker stands at about (186, 211) and the off side is +x (for a
/// right-handed batter). [leg] marks leg-side spots, [behindSquare] those behind square on the leg side.
class FieldPos {
  final String id, name;
  final double x, y;
  final Zone zone;
  final bool leg, behindSquare;
  const FieldPos(this.id, this.name, this.x, this.y, this.zone, {this.leg = false, this.behindSquare = false});
  bool get deep => zone == Zone.deep;
}

const List<FieldPos> fieldPositions = [
  FieldPos('slip1', 'First slip', 196, 238, Zone.slip),
  FieldPos('slip2', 'Second slip', 205, 235, Zone.slip),
  FieldPos('slip3', 'Third slip', 213, 231, Zone.slip),
  FieldPos('gully', 'Gully', 224, 224, Zone.slip),
  FieldPos('legslip', 'Leg slip', 166, 238, Zone.slip, leg: true, behindSquare: true),
  FieldPos('silly', 'Silly point', 207, 203, Zone.close),
  FieldPos('shortleg', 'Short leg', 163, 207, Zone.close, leg: true),
  FieldPos('point', 'Point', 262, 206, Zone.ring),
  FieldPos('cover', 'Cover', 250, 158, Zone.ring),
  FieldPos('midoff', 'Mid-off', 212, 118, Zone.ring),
  FieldPos('midon', 'Mid-on', 150, 118, Zone.ring, leg: true),
  FieldPos('midwicket', 'Midwicket', 108, 160, Zone.ring, leg: true),
  FieldPos('squareleg', 'Square leg', 102, 212, Zone.ring, leg: true),
  FieldPos('shortfine', 'Short fine leg', 140, 262, Zone.ring, leg: true, behindSquare: true),
  FieldPos('thirdman', 'Third man', 262, 322, Zone.deep),
  FieldPos('deeppoint', 'Deep point', 334, 210, Zone.deep),
  FieldPos('deepcover', 'Deep cover', 304, 104, Zone.deep),
  FieldPos('longoff', 'Long-off', 216, 32, Zone.deep),
  FieldPos('longon', 'Long-on', 144, 32, Zone.deep, leg: true),
  FieldPos('deepmid', 'Deep midwicket', 52, 104, Zone.deep, leg: true),
  FieldPos('deepsq', 'Deep square leg', 28, 214, Zone.deep, leg: true),
  FieldPos('fineleg', 'Fine leg', 104, 334, Zone.deep, leg: true, behindSquare: true),
];

FieldPos fieldPos(String id) => fieldPositions.firstWhere((p) => p.id == id);

/// Nine fielders (the bowler and keeper are not counted), by position id.
class FieldSetup {
  final List<String> spots;
  const FieldSetup(this.spots);

  List<FieldPos> get positions => [for (final s in spots) fieldPos(s)];
  int count(Zone z) => positions.where((p) => p.zone == z).length;
  int get deepCount => count(Zone.deep);
  int get legCount => positions.where((p) => p.leg).length;
  int get behindSquareLeg => positions.where((p) => p.behindSquare).length;

  List<String> toJson() => spots;
  factory FieldSetup.fromJson(List l) => FieldSetup(List<String>.from(l));

  @override
  bool operator ==(Object other) => other is FieldSetup && other.spots.join(',') == spots.join(',');
  @override
  int get hashCode => spots.join(',').hashCode;
}

/// The preset fields as named positions, with no more than [maxDeep] fielders out deep.
FieldSetup presetSetup(FieldPreset p, int maxDeep) {
  final base = switch (p) {
    FieldPreset.attacking => ['slip1', 'slip2', 'gully', 'point', 'cover', 'midoff', 'midon', 'shortleg', 'fineleg'],
    FieldPreset.balanced => [
      'slip1',
      'point',
      'cover',
      'midoff',
      'midon',
      'midwicket',
      'squareleg',
      'fineleg',
      'thirdman',
    ],
    FieldPreset.defensive => [
      'deeppoint',
      'deepcover',
      'longoff',
      'longon',
      'deepmid',
      'deepsq',
      'fineleg',
      'thirdman',
      'cover',
    ],
  };
  // fielders brought into the ring when the powerplay allows fewer out deep
  const inside = {
    'deeppoint': 'point',
    'deepcover': 'cover',
    'longoff': 'midoff',
    'longon': 'midon',
    'deepmid': 'midwicket',
    'deepsq': 'squareleg',
    'fineleg': 'shortfine',
    'thirdman': 'gully',
  };
  final out = List.of(base);
  var deep = out.where((s) => fieldPos(s).deep).length;
  for (var i = 0; i < out.length && deep > maxDeep; i++) {
    final s = out[i];
    final swap = inside[s];
    if (swap != null && !out.contains(swap)) {
      out[i] = swap;
      deep--;
    } else if (fieldPos(s).deep) {
      final spare = fieldPositions.firstWhere((p) => p.zone == Zone.ring && !out.contains(p.id));
      out[i] = spare.id;
      deep--;
    }
  }
  return FieldSetup(out);
}

/// Fielders allowed outside the 30-yard circle in an over (ICC playing conditions for men's
/// T20Is and ODIs: 2 in the powerplay; ODIs 4 in overs 11-40 and 5 after; T20Is 5 after the powerplay).
int maxDeepFielders(FormatRules rules, int over, {int? inningsOvers}) {
  if (rules.isTest) return 9;
  if (inningsOvers == 1) return 5; // a super over has no powerplay
  if (over < rules.powerplayEnd) return 2;
  if (rules.overs == 50 && over < 40) return 4;
  return 5;
}

/// Why a field breaks the laws, or null. Law 28.4 allows at most two fielders behind square on the
/// leg side; the playing conditions above limit fielders out deep; and at most five may be on the leg side.
String? checkField(FieldSetup f, FormatRules rules, int over, {int? inningsOvers}) {
  if (f.spots.length != 9) return 'Place exactly 9 fielders.';
  if (f.spots.toSet().length != 9) return 'Two fielders are in the same spot.';
  final max = maxDeepFielders(rules, over, inningsOvers: inningsOvers);
  if (f.deepCount > max) {
    return max == 2
        ? 'In the powerplay only 2 fielders may be out deep.'
        : 'Only $max fielders may be out deep in this over.';
  }
  if (f.behindSquareLeg > 2) return 'Only 2 fielders may stand behind square on the leg side.';
  if (f.legCount > 5) return 'No more than 5 fielders may be on the leg side.';
  return null;
}

/// Multipliers on (wicket chance, expected runs) for a field you placed yourself. Tuned so the
/// three presets' positions land close to the preset numbers in [fieldEffect]. Catchers raise the
/// wicket chance and leak runs; fielders out deep save runs and take fewer wickets. A side of the
/// ground with fewer than two fielders leaks runs.
(double, double) customFieldEffect(FieldSetup f) {
  final s = f.count(Zone.slip), c = f.count(Zone.close), d = f.deepCount;
  var w = 1 + 0.03 * (s - 1) + 0.03 * c - 0.0225 * (d - 4);
  var r = 1 + 0.008 * (s - 1 + c) - 0.013 * (d - 4);
  final leg = f.legCount, off = 9 - leg;
  if (leg < 2 || off < 2) r *= 1.06;
  w = w.clamp(0.8, 1.25);
  r = r.clamp(0.88, 1.15);
  return (w, r);
}

// -- line and length

enum BowlingPlan { stock, yorkers, bouncers, wide, stumps }

const Map<BowlingPlan, String> bowlingPlanNames = {
  BowlingPlan.stock: 'Stock ball',
  BowlingPlan.yorkers: 'Yorkers',
  BowlingPlan.bouncers: 'Bouncers',
  BowlingPlan.wide: 'Wide of off stump',
  BowlingPlan.stumps: 'Attack the stumps',
};

const Map<BowlingPlan, String> bowlingPlanHints = {
  BowlingPlan.stock: 'Good length, the bowler\'s usual ball.',
  BowlingPlan.yorkers: 'Full at the toes. Saves runs at the death; easier to hit earlier on.',
  BowlingPlan.bouncers: 'Short at the body. Hurries tail-enders; good batters score off it.',
  BowlingPlan.wide: 'Outside off stump. Fewer runs, fewer wickets, a few more wides.',
  BowlingPlan.stumps: 'Straight at the stumps. More bowled and lbw, more runs off the pads.',
};

/// Multipliers on (wicket chance, expected runs) for a plan in a phase against a batter.
(double, double) planEffect(BowlingPlan plan, String phase, Player batter) {
  final tail = batter.batRating < 45;
  return switch (plan) {
    BowlingPlan.stock => (1.0, 1.0),
    BowlingPlan.yorkers => phase == 'death' ? (1.05, 0.90) : (1.02, 1.03),
    BowlingPlan.bouncers => tail ? (1.15, 0.98) : (1.04, 1.06),
    BowlingPlan.wide => (0.90, 0.90),
    BowlingPlan.stumps => (1.07, 1.04),
  };
}

/// Multiplier on the chance of a wide for a plan.
double planWideFactor(BowlingPlan plan) => switch (plan) {
  BowlingPlan.wide => 1.4,
  BowlingPlan.bouncers => 1.25,
  BowlingPlan.yorkers => 1.15,
  _ => 1.0,
};

// -- batter instructions

/// Instruction for one batter, added to the over's aggression (1 to 5).
const Map<int, String> batterIntentNames = {-1: 'Anchor', 0: 'As called', 1: 'Go hard'};

// -- conditions

enum Weather { sunny, overcast, humid }

const Map<Weather, String> weatherNames = {
  Weather.sunny: 'Sunny',
  Weather.overcast: 'Overcast',
  Weather.humid: 'Humid evening',
};

/// The groundsman's word on a pitch from its run and wicket factors (see Match).
String pitchReport(double runs, double wickets) {
  if (runs >= 1.10 && wickets <= 0.97) return 'Flat and hard: a batting paradise';
  if (runs >= 1.04) return 'Good for batting';
  if (wickets >= 1.08 || runs <= 0.90) return 'Green and lively: helps the bowlers';
  if (wickets >= 1.03 || runs <= 0.96) return 'Slightly in the bowlers\' favour';
  return 'An even contest';
}

const Map<Weather, String> weatherEffects = {
  Weather.sunny: 'No help for anyone.',
  Weather.overcast: 'The new ball will swing: more wickets early on.',
  Weather.humid: 'Dew later on: the side bowling second will find it harder.',
};

// -- rain rule

/// Share of a side's run-scoring resources still left with [oversLeft] overs and [wicketsLost]
/// wickets down, out of a full 50 overs with all 10 wickets (1.0).
///
/// This is the game's own resource curve, shaped like the published Duckworth-Lewis-Stern idea
/// (resources fall with overs used and wickets lost). It is not the official DLS table.
double rainResources(double oversLeft, int wicketsLost) {
  const b = 0.0274;
  final w = wicketsLost.clamp(0, 10);
  if (w >= 10 || oversLeft <= 0) return 0;
  final f = math.pow((10 - w) / 10, 1.3).toDouble();
  final norm = 1 - math.exp(-50 * b);
  return f * (1 - math.exp(-b * oversLeft / f)) / norm;
}

/// The revised target for a side batting second whose innings is cut from [fromOvers] to [toOvers]
/// after [oversDone] overs with [wickets] down, chasing [firstRuns] made in [inningsOvers] overs.
int rainTarget(int firstRuns, int inningsOvers, int oversDone, int wickets, int fromOvers, int toOvers) {
  final r1 = rainResources(inningsOvers.toDouble(), 0);
  final lost =
      rainResources((fromOvers - oversDone).toDouble(), wickets) -
      rainResources((toOvers - oversDone).toDouble(), wickets);
  final r2 = rainResources(fromOvers.toDouble(), 0) - lost;
  return (firstRuns * r2 / r1).floor() + 1;
}

/// Overs a limited-overs chase must last for a result (ICC: 5 in T20Is, 20 in ODIs).
int minimumOvers(FormatRules rules) => rules.overs <= 20 ? 5 : 20;

// -- fatigue

/// Overs in a row a bowler can bowl before tiring.
int freshSpell(FormatRules rules) => rules.isTest ? 6 : 4;

/// Multipliers on (wicket chance, runs) for a bowler starting the [spellOver]th over of a spell.
(double, double) fatigueEffect(FormatRules rules, int spellOver) {
  final extra = math.min(5, math.max(0, spellOver - freshSpell(rules)));
  return (1 - 0.04 * extra, 1 + 0.04 * extra);
}

/// Chance a bowler breaks down in an over.
double injuryChance(FormatRules rules, int spellOver) => 0.0012 + 0.0008 * math.max(0, spellOver - freshSpell(rules));

// -- form and leadership

/// Captain's lift on the fielding side's wicket chance: up to 3% for a captain with 100 or more
/// international matches in the data.
double leadershipBonus(Player captain) => 1 + 0.03 * math.min(1, captain.caps / 100);

/// Difficulty: how well the computer coach makes its calls, and an edge for one side.
enum Difficulty { easy, normal, hard }

const Map<Difficulty, String> difficultyNames = {
  Difficulty.easy: 'Easy',
  Difficulty.normal: 'Normal',
  Difficulty.hard: 'Hard',
};

const Map<Difficulty, String> difficultyHints = {
  Difficulty.easy: 'Simple calls from the computer coach, and a small edge for your side.',
  Difficulty.normal: 'The computer coach plays its best, with no edge for anyone.',
  Difficulty.hard: 'Sharper calls (line and length, fresh bowlers) and a small edge for the computer.',
};

/// Edge given to a side: + makes it bat and bowl a little better.
const double difficultyEdge = 0.04;

/// Deterministic number in [0, 1) from two integers, for choices that must not use the match's
/// random numbers (so replays and earlier results stay the same).
double hashRand(int a, int b) {
  final v = math.sin(a * 12.9898 + b * 78.233) * 43758.5453;
  return v - v.floorToDouble();
}

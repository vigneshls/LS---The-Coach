import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:cricket_engine/cricket_engine.dart';

/// The match is drawn top-down in 2D. World units: the ground is a circle of radius 171 centred
/// on (180, 180). The bowler runs in from small y towards the striker at y = 211.

/// Original kit colours for each nation (plain colour pairs, no crests or logos).
class Kit {
  final Color shirt, pants, cap;
  const Kit(this.shirt, this.pants, this.cap);
}

const Map<String, Kit> nationKits = {
  'India': Kit(Color(0xFF2563EB), Color(0xFF1C3F8F), Color(0xFF0B1F45)),
  'Australia': Kit(Color(0xFFF2C230), Color(0xFF1E6B3A), Color(0xFF1E6B3A)),
  'England': Kit(Color(0xFF1E3A8A), Color(0xFF16245C), Color(0xFFB91C1C)),
  'Pakistan': Kit(Color(0xFF15803D), Color(0xFF0F5A2B), Color(0xFF0B3D1E)),
  'South Africa': Kit(Color(0xFF166534), Color(0xFFCA8A04), Color(0xFF14532D)),
  'New Zealand': Kit(Color(0xFF1F2937), Color(0xFF111827), Color(0xFF0B0F17)),
  'Sri Lanka': Kit(Color(0xFF1D4ED8), Color(0xFFEAB308), Color(0xFF1E3A8A)),
  'West Indies': Kit(Color(0xFF7F1D1D), Color(0xFF5B1414), Color(0xFFCA8A04)),
  'Bangladesh': Kit(Color(0xFF047857), Color(0xFFB91C1C), Color(0xFF064E3B)),
  'Afghanistan': Kit(Color(0xFF2563EB), Color(0xFFDC2626), Color(0xFF111827)),
  'Ireland': Kit(Color(0xFF22C55E), Color(0xFF166534), Color(0xFF14532D)),
  'Zimbabwe': Kit(Color(0xFFDC2626), Color(0xFF14532D), Color(0xFFEAB308)),
};

const Map<String, String> nationCodes = {
  'India': 'IND',
  'Australia': 'AUS',
  'England': 'ENG',
  'Pakistan': 'PAK',
  'South Africa': 'SA',
  'New Zealand': 'NZ',
  'Sri Lanka': 'SL',
  'West Indies': 'WI',
  'Bangladesh': 'BAN',
  'Afghanistan': 'AFG',
  'Ireland': 'IRE',
  'Zimbabwe': 'ZIM',
};

String codeFor(String nation) =>
    nationCodes[nation] ??
    franchiseByName(nation)?.short ??
    nation.substring(0, math.min(3, nation.length)).toUpperCase();

/// Kits you changed in the editor: team name to (shirt, trim).
final Map<String, (int, int)> kitOverrides = {};

Color _darker(Color c, double f) => Color.from(alpha: 1, red: c.r * f, green: c.g * f, blue: c.b * f);

const Kit umpireKit = Kit(Color(0xFF7DD3FC), Color(0xFF1F2937), Color(0xFFF8FAFC));

Kit kitFor(String nation) {
  final o = kitOverrides[nation];
  if (o != null) return Kit(Color(o.$1), _darker(Color(o.$1), 0.45), Color(o.$2));
  final f = franchiseByName(nation);
  if (f != null) return Kit(Color(f.primary), _darker(Color(f.primary), 0.45), Color(f.secondary));
  return nationKits[nation] ?? const Kit(Color(0xFF64748B), Color(0xFF334155), Color(0xFF1E293B));
}

/// Fielder spots (world units) for each preset, keeper excluded.
const Map<FieldPreset, List<(double, double)>> fieldSpots = {
  FieldPreset.attacking: [
    (194, 236),
    (203, 234),
    (214, 229),
    (232, 212),
    (226, 158),
    (204, 104),
    (150, 104),
    (156, 206),
    (118, 302),
  ],
  FieldPreset.balanced: [
    (196, 238),
    (266, 200),
    (252, 138),
    (208, 88),
    (152, 88),
    (104, 148),
    (96, 214),
    (128, 312),
    (252, 304),
  ],
  FieldPreset.defensive: [
    (326, 200),
    (304, 96),
    (216, 60),
    (144, 60),
    (56, 104),
    (36, 212),
    (106, 334),
    (262, 332),
    (242, 150),
  ],
};

/// Fielder positions in world units, keeper excluded.
typedef Spots = List<(double, double)>;

/// The spots of a field placed fielder by fielder.
Spots spotsOfSetup(FieldSetup f) => [for (final p in f.positions) (p.x, p.y)];

/// The spots to draw for a preset, or for a custom field when there is one.
Spots spotsFor(FieldPreset preset, [FieldSetup? custom]) => custom != null ? spotsOfSetup(custom) : fieldSpots[preset]!;

enum Shot { dot, run, four, six, bowled, lbw, stumped, caught, runOut, wide, bye }

/// How one ball from the engine is drawn: where the ball goes and what the label says.
class BallPlan {
  final Shot shot;
  final double tx, ty, peak;
  final String chip, label, text;
  final int runs;
  final bool wicket, legal;

  /// A review shown on screen after the umpire's call, or null.
  final Drs? drs;

  /// Seconds of the ball not shown: an over that goes on after you decided a review starts that
  /// ball at its label, since the delivery was already shown.
  final double skip;
  const BallPlan(
    this.shot,
    this.tx,
    this.ty,
    this.peak,
    this.chip,
    this.label,
    this.text,
    this.runs,
    this.wicket,
    this.legal, {
    this.drs,
    this.skip = 0,
    this.waitText,
    this.pitchLength = 0.5,
    this.pitchLine = 0.2,
  });

  /// Where the ball pitched, as the engine says: [pitchLength] 0 (yorker) to 1 (bouncer);
  /// [pitchLine] -1 (down leg) to 1 (wide of off), 0 at the stumps.
  final double pitchLength, pitchLine;

  /// Commentary while the third umpire is still checking, so the line does not give the verdict away.
  final String? waitText;

  /// Seconds this ball takes on screen, the review included.
  double get seconds => ballSeconds - skip + (drs == null ? 0 : drsSeconds);

  /// Seconds from the start of this ball on screen to [at] seconds into the delivery (negative when skipped).
  double timeOf(double at) => at - skip + (drs != null && at >= labelStart ? drsSeconds : 0);
}

/// A DRS review as the big screen shows it: the on-field call, who reviewed, the checks, the verdict.
class Drs {
  final String umpire, reviewer;
  final List<(String, String)> checks; // (what, result)
  final String verdict;
  final bool out;
  const Drs(this.umpire, this.reviewer, this.checks, this.verdict, this.out);
}

/// How long a review holds the over: the umpire, the review, ball tracking, the verdict.
const double drsSeconds = 4.2;

/// Total seconds an over of [plans] takes on screen.
double overSeconds(List<BallPlan> plans) => plans.fold(0.0, (a, p) => a + p.seconds);

/// Which ball is on screen [t] seconds into the over, how far into it (as if there were no
/// review), and how far through its review (0 to 1), if one is showing.
(int, double, double?) ballAt(List<BallPlan> plans, double t) {
  var start = 0.0;
  for (var k = 0; k < plans.length; k++) {
    final p = plans[k];
    if (t < start + p.seconds) {
      var local = t - start + p.skip;
      double? review;
      if (p.drs != null && local >= labelStart) {
        if (local < labelStart + drsSeconds) {
          review = (local - labelStart) / drsSeconds;
          local = labelStart - 0.001;
        } else {
          local -= drsSeconds;
        }
      }
      return (k, local, review);
    }
    start += p.seconds;
  }
  return (plans.length, t - start, null);
}

/// Start time of each ball in an over, in seconds.
List<double> ballStarts(List<BallPlan> plans) {
  final out = <double>[];
  var start = 0.0;
  for (final p in plans) {
    out.add(start);
    start += p.seconds;
  }
  return out;
}

/// The striker takes guard at the popping crease, just off-side of middle stump, with the bat grounded
/// in front of the stumps. The off side is +x.
const double strikerY = 211.5, strikerX = 181.4;
const double keeperY = 232, umpireY = 137, nonStrikerX = 183.4, nonStrikerY = 151.5;

/// A point on the striker's bat: [s] of the way from the hands (0) to the toe (1), for a striker
/// standing at ([x], [y]) with the bat at [angle] degrees (0: straight down in front of the stumps;
/// negative swings it to the off side, positive to the leg side). World units, z is height.
(double, double, double) batPoint(double x, double y, double angle, double s) {
  final a = angle * math.pi / 180;
  final hx = x - 0.4, hy = y, hz = 3.6;
  final tx = hx - 3.6 * math.sin(a) * 0.6, ty = y - 1.2 * math.cos(a), tz = 3.6 - 3.4 * math.cos(a).abs();
  return (hx + (tx - hx) * s, hy + (ty - hy) * s, hz + (tz - hz) * s);
}

double _rnd(int seed, int k) {
  final v = math.sin(seed * 12.9898 + k * 78.233) * 43758.5453;
  return v - v.floorToDouble();
}

(double, double) _inside(double x, double y, double r) {
  final dx = x - 180, dy = y - 180, d = math.sqrt(dx * dx + dy * dy);
  if (d <= r) return (x, y);
  return (180 + dx * r / d, 180 + dy * r / d);
}

/// [resumed]: this ball's delivery was already shown before you decided its review.
BallPlan planBall(BallEvent e, FieldPreset field, {bool resumed = false, Spots? spots}) {
  final seed = e.innings * 1000 + e.over * 10 + e.ball;
  // the engine draws the shot's direction the same way, for the wagon wheel
  final a = e.angle != 0 ? e.angle : _rnd(seed, 1) * 2 * math.pi;
  (double, double) fromStriker(double dist) =>
      _inside(strikerX + dist * math.cos(a), strikerY + dist * math.sin(a), 160);
  (double, double) toBoundary(double r) => (180 + r * math.cos(a), 180 + r * math.sin(a));
  spots ??= fieldSpots[field]!;
  final catcher = spots[(seed * 7) % spots.length];

  final r = e.review;
  if (r != null) return _appealPlan(e, r, seed, resumed);

  String chip;
  if (e.wicket.isNotEmpty) {
    chip = 'W';
  } else if (e.extraType == 'wide') {
    chip = 'Wd';
  } else if (e.extraType == 'noball') {
    chip = 'Nb';
  } else {
    chip = e.total == 0 ? '•' : '${e.total}';
  }

  Shot shot;
  double tx, ty, peak = 0;
  String label;
  switch (e.wicket) {
    case 'bowled':
      (shot, tx, ty, label) = (Shot.bowled, 180, 215, 'BOWLED!');
    case 'lbw':
      (shot, tx, ty, label) = (Shot.lbw, strikerX - 0.3, strikerY - 1, 'LBW!');
    case 'stumped':
      (shot, tx, ty, label) = (Shot.stumped, 180, keeperY, 'STUMPED!');
    case 'caught':
      (shot, tx, ty, label) = (Shot.caught, catcher.$1, catcher.$2, 'CAUGHT!');
      peak = 30 + 20 * _rnd(seed, 2);
    case 'run out':
      (shot, tx, ty, label) = (Shot.runOut, catcher.$1, catcher.$2, 'RUN OUT!');
    default:
      if (e.extraType == 'wide') {
        (shot, tx, ty, label) = (Shot.wide, 186.5, keeperY, e.total > 1 ? 'WIDE +${e.total}' : 'WIDE');
      } else if (e.extraType == 'bye') {
        (shot, tx, ty, label) = (Shot.bye, 180, keeperY, '${e.extras} BYE${e.extras == 1 ? '' : 'S'}');
      } else if (e.runsBatter == 6) {
        final b = toBoundary(176);
        (shot, tx, ty, peak, label) = (Shot.six, b.$1, b.$2, 60, 'SIX!');
      } else if (e.runsBatter == 4) {
        final b = toBoundary(171);
        (shot, tx, ty, label) = (Shot.four, b.$1, b.$2, 'FOUR!');
      } else if (e.runsBatter == 0) {
        (shot, tx, ty, label) = (Shot.dot, 179 + 4 * _rnd(seed, 3), 196, 'DOT BALL');
      } else {
        final p = fromStriker(e.runsBatter == 1 ? 55 + 25 * _rnd(seed, 4) : 110 + 30 * _rnd(seed, 4));
        (shot, tx, ty) = (Shot.run, p.$1, p.$2);
        label = '${e.runsBatter} RUN${e.runsBatter == 1 ? '' : 'S'}';
      }
      if (e.extraType == 'noball') label = 'NO BALL · $label';
  }
  return BallPlan(
    shot,
    tx,
    ty,
    peak,
    chip,
    label,
    e.text,
    e.total,
    e.wicket.isNotEmpty,
    e.legal,
    pitchLength: e.length,
    pitchLine: e.line,
  );
}

/// A ball with an appeal for lbw or caught behind: the umpire's call, then the review if there was one.
/// While you are still deciding, the ball ends on the umpire's call.
BallPlan _appealPlan(BallEvent e, Review r, int seed, bool resumed) {
  final lbw = r.kind == 'lbw';
  final out = r.resolved ? r.finalOut : r.umpireOut;
  final Shot shot;
  if (lbw) {
    shot = Shot.lbw;
  } else {
    shot = out ? Shot.caught : Shot.dot;
  }
  final (tx, ty) = lbw ? (strikerX - 0.3, strikerY - 1) : (180.0 + 2 * _rnd(seed, 3), keeperY);
  final String label;
  if (!r.resolved) {
    label = r.umpireOut ? 'GIVEN OUT · REVIEW?' : 'NOT OUT · REVIEW?';
  } else if (out) {
    label = lbw ? 'LBW!' : 'CAUGHT BEHIND!';
  } else {
    label = r.reviewed ? 'NOT OUT' : 'APPEAL · NOT OUT';
  }
  final chip = !r.resolved ? '?' : (out ? 'W' : '•');
  return BallPlan(
    shot,
    tx,
    ty,
    shot == Shot.caught ? 6 : 0,
    chip,
    label,
    e.text,
    e.total,
    r.resolved && out,
    e.legal,
    drs: r.reviewed ? Drs(r.umpireText, '${r.reviewedBy} review', r.checks, r.verdict, r.finalOut) : null,
    skip: resumed ? labelStart - 0.05 : 0,
    waitText: r.reviewed ? '${e.text.split('. ').first}. ${r.reviewedBy} review: the third umpire is checking.' : null,
    pitchLength: e.length,
    pitchLine: e.line,
  );
}

/// Seconds each ball takes on screen: run-up and delivery, the shot, then the label.
const double ballSeconds = 2.8, shotStart = 1.0, labelStart = 2.1;

enum Role { fielder, keeper, striker, nonStriker, bowler, umpire }

class Figure {
  final double wx, wy;
  final Kit kit;
  final Role role;
  final int id;
  const Figure(this.wx, this.wy, this.kit, this.role, [this.id = 0]);
}

/// Everything the painter needs for one frame.
class Frame {
  final List<Figure> figures;
  final double armAngle, batAngle, stumpsTilt, runPhase;
  final (double, double, double) ball;
  final (double, double, double)? trail;
  final bool ballOn;
  final String? label;
  final Shot? labelShot;
  final int ballsDone;
  final String commentary;

  /// The broadcast camera pulls back after a big hit: [zoom] below 1 shows more of the ground,
  /// centred on the ground point [focus].
  final double zoom;
  final (double, double, double) focus;
  const Frame(
    this.figures,
    this.armAngle,
    this.batAngle,
    this.stumpsTilt,
    this.runPhase,
    this.ball,
    this.trail,
    this.ballOn,
    this.label,
    this.labelShot,
    this.ballsDone,
    this.commentary, {
    this.zoom = 1,
    this.focus = (strikerX, strikerY, 0),
  });
}

double _lerp(double a, double b, double p) => a + (b - a) * p;
double _ease(double p) => 1 - (1 - p) * (1 - p);
double _clamp(double p) => p < 0 ? 0 : (p > 1 ? 1 : p);

/// Works out the frame [t] seconds into an over of [plans], with fielders [glide] of the way
/// from [fromField] to [toField].
Frame frameAt(
  List<BallPlan> plans,
  double t,
  Spots fromField,
  Spots toField,
  double glide,
  Kit batting,
  Kit bowling,
  String idleText,
) {
  final (i, local, reviewing) = ballAt(plans, t);
  var done = 0;
  for (var k = 0; k < plans.length; k++) {
    if (k < i || (k == i && local >= labelStart)) done++;
  }
  // release point: the bowler's hand, straight overhead at the bowling crease, close to the stumps
  const rx = 177.8, ry = 146.5, rh = 7.6;
  var bw = (rx, ry, rh);
  (double, double, double)? trail;
  var ballOn = false;
  double bowlerX = 173, bowlerY = 130, armA = 0, batA = 25, tilt = 0, run = 0;
  String? label;
  Shot? labelShot;
  var comm = idleText;
  var zoom = 1.0;
  var focus = (strikerX, strikerY, 0.0);
  void pullBack(BallPlan b, double q) {
    final target = switch (b.shot) {
      Shot.six => 0.42,
      Shot.four => 0.45,
      Shot.caught || Shot.runOut => 0.55,
      Shot.run => b.runs >= 2 ? 0.55 : 0.72,
      _ => 1.0,
    };
    if (target == 1.0) return;
    zoom = _lerp(1, target, q);
    final fy = math.max(bw.$2, 120.0);
    focus = (_lerp(strikerX, bw.$1, 0.85 * q), _lerp(strikerY, fy, 0.85 * q), bw.$3 * 0.8 * q);
  }

  if (i < plans.length) {
    final b = plans[i];
    comm = reviewing != null && reviewing < 0.8 ? (b.waitText ?? b.text) : b.text;
    final hits = !(b.shot == Shot.wide || b.shot == Shot.bye || b.shot == Shot.bowled || b.shot == Shot.stumped);
    // the bat swings towards where the ball is hit: left of screen is negative x
    final dir = math.atan2(b.tx - strikerX, -(b.ty - strikerY)) * 180 / math.pi;
    var swingTo = b.shot == Shot.dot ? -10.0 : -dir.clamp(-150.0, 150.0);
    if (b.shot == Shot.lbw) swingTo = -50; // plays across the line and misses
    if (!hits) swingTo = -60;
    // where the ball pitches, from the engine's line and length, straight down the strip
    final pitchY = 207 - 30 * _clamp(b.pitchLength);
    final pitchX = b.shot == Shot.wide ? 184.6 : 180 + 2.2 * b.pitchLine.clamp(-1.0, 1.0);
    // where it reaches the striker: the middle of the bat, the pad, the stumps, or past the bat
    final (endX, endY, endZ) = switch (b.shot) {
      Shot.bowled => (180.0, 214.6, 1.3),
      Shot.lbw => (strikerX - 0.3, strikerY - 1, 1.2),
      Shot.wide => (186.4, strikerY - 1, 2.6),
      Shot.bye => (179.0, strikerY - 0.5, 1.2),
      Shot.stumped => (182.8, strikerY - 1, 2.0),
      _ => batPoint(strikerX, strikerY, swingTo, 0.72),
    };
    if (local < shotStart) {
      final p = local / shotStart;
      final runP = _clamp(p / 0.55);
      bowlerY = _lerp(130, 146, runP);
      bowlerX = _lerp(173, rx, runP);
      run = p * 9;
      armA = 360 * _clamp((p - 0.40) / 0.22);
      final q = _clamp((p - 0.62) / 0.38);
      ballOn = p > 0.62;
      // the ball travels at an even pace down the pitch, so it bounces when it reaches its length
      final f = ((pitchY - ry) / (endY - ry)).clamp(0.2, 0.95);
      if (q < f) {
        final u = q / f;
        bw = (_lerp(rx, pitchX, u), _lerp(ry, pitchY, u), _lerp(rh, 0, u * u));
      } else {
        final u = (q - f) / (1 - f);
        bw = (_lerp(pitchX, endX, u), _lerp(pitchY, endY, u), endZ * (1 - (1 - u) * (1 - u)));
      }
      batA = p > 0.86 ? _lerp(25, swingTo, _ease(_clamp((p - 0.86) / 0.14))) : _lerp(25, 70, _clamp((p - 0.55) / 0.3));
    } else if (local < labelStart) {
      bowlerY = 150;
      bowlerX = rx;
      armA = 360;
      batA = swingTo;
      ballOn = true;
      final q = _ease((local - shotStart) / (labelStart - shotStart));
      if (b.shot == Shot.bowled) {
        bw = (180, 216, 1);
        tilt = 30 * _clamp((local - shotStart) / 0.2);
      } else if (b.shot == Shot.lbw) {
        bw = (_lerp(endX, strikerX + 0.4, q), _lerp(endY, 205, q), endZ * (1 - q));
      } else {
        double hAt(double qq) => b.peak > 0 ? endZ + b.peak * math.sin(math.pi * qq) : endZ * (1 - qq);
        bw = (_lerp(endX, b.tx, q), _lerp(endY, b.ty, q), hAt(q));
        final q0 = math.max(0.0, q - 0.18);
        if (hits) trail = (_lerp(endX, b.tx, q0), _lerp(endY, b.ty, q0), hAt(q0));
        if (b.shot == Shot.stumped) tilt = 30 * _clamp((local - shotStart - 0.5) / 0.2);
      }
      pullBack(b, _ease(_clamp((local - shotStart) / 0.8)));
    } else {
      bowlerY = 152;
      bowlerX = rx;
      armA = 360;
      batA = _lerp(swingTo, 25, _clamp((local - labelStart) / 0.5));
      ballOn = b.shot == Shot.dot || b.shot == Shot.run || b.shot == Shot.lbw;
      bw = b.shot == Shot.lbw ? (strikerX + 0.4, 205, 0) : (b.tx, b.ty, 0);
      if (b.shot == Shot.bowled || b.shot == Shot.stumped) tilt = 30;
      label = b.label;
      labelShot = b.shot;
      pullBack(b, 1);
    }
  }

  final g = _ease(_clamp(glide));
  final from = fromField, to = toField;
  final spots = [for (var j = 0; j < to.length; j++) (_lerp(from[j].$1, to[j].$1, g), _lerp(from[j].$2, to[j].$2, g))];
  // the batters run between the wickets, and the nearest fielder goes after the ball
  var (sx, sy, nx, ny) = (strikerX, strikerY, nonStrikerX, nonStrikerY);
  if (i < plans.length && local >= shotStart) {
    final b = plans[i];
    final q = _clamp((local - shotStart) / (labelStart - shotStart));
    if (b.shot == Shot.run || b.shot == Shot.runOut || (b.shot == Shot.bye && b.runs > 0)) {
      final legs = b.shot == Shot.runOut ? 0.6 : b.runs.toDouble();
      final d = q * legs,
          m = d % 2,
          tri = local >= labelStart && b.shot != Shot.runOut ? legs % 2 : (m < 1 ? m : 2 - m);
      sy = _lerp(strikerY, nonStrikerY, tri);
      sx = _lerp(strikerX, nonStrikerX, tri);
      ny = _lerp(nonStrikerY, strikerY, tri);
      nx = _lerp(nonStrikerX, strikerX, tri);
    }
    final chases = b.shot == Shot.run || b.shot == Shot.four || b.shot == Shot.caught || b.shot == Shot.runOut;
    if (chases && spots.isNotEmpty) {
      var best = 0;
      double dist(int j) => math.pow(spots[j].$1 - b.tx, 2) + math.pow(spots[j].$2 - b.ty, 2).toDouble();
      for (var j = 1; j < spots.length; j++) {
        if (dist(j) < dist(best)) best = j;
      }
      final reach = b.shot == Shot.four ? 0.8 : 1.0;
      final p = b.shot == Shot.caught ? _ease(q) : _ease(q) * reach;
      spots[best] = (_lerp(spots[best].$1, b.tx, p), _lerp(spots[best].$2, b.ty, p));
    }
  }
  final figures = <Figure>[
    for (var j = 0; j < spots.length; j++) Figure(spots[j].$1, spots[j].$2, bowling, Role.fielder, j),
    Figure(180, keeperY, bowling, Role.keeper, 9),
    Figure(sx, sy, batting, Role.striker, 10),
    Figure(nx, ny, batting, Role.nonStriker, 11),
    Figure(bowlerX, bowlerY, bowling, Role.bowler, 12),
    const Figure(181.5, umpireY, umpireKit, Role.umpire, 13),
  ]..sort((a, b) => b.wy.compareTo(a.wy));

  return Frame(
    figures,
    armA,
    batA,
    tilt,
    run,
    bw,
    trail,
    ballOn,
    label,
    labelShot,
    done,
    comm,
    zoom: zoom,
    focus: focus,
  );
}

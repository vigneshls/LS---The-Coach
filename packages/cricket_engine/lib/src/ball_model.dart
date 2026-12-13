import 'dart:math' as math;

import 'data.dart';

const List<int> runOutcomes = [0, 1, 2, 3, 4, 6];

/// Outcome probabilities for one delivery. Keys: 0,1,2,3,4,6 as int; wicket; runOut.
class BallProbs {
  final Map<int, double> runs;
  final double wicket;
  final double runOut;
  const BallProbs(this.runs, this.wicket, this.runOut);
}

class PhaseRates {
  final Map<String, double> p;
  final double widePerBall, noballPerBall, byeRunsPerBall;
  PhaseRates(this.p, this.widePerBall, this.noballPerBall, this.byeRunsPerBall);
}

class BallModel {
  final String format;
  final Means means;
  final Map<String, PhaseRates> rates;
  final double wicketScale, runScale, playerWeight, pitchSpread;
  final Map<String, (double, double)> state;

  BallModel._(
    this.format,
    this.means,
    this.rates,
    this.wicketScale,
    this.runScale,
    this.playerWeight,
    this.pitchSpread,
    this.state,
  );

  /// [baseRates] is decoded base_rates.json, [calibration] decoded calibration.json.
  factory BallModel(String format, Means means, Map<String, dynamic> baseRates, Map<String, dynamic> calibration) {
    final pr = baseRates['formats'][format]['phase_rates'] as Map<String, dynamic>;
    final rates = <String, PhaseRates>{};
    pr.forEach((ph, v) {
      final p = (v['p'] as Map<String, dynamic>).map((k, x) => MapEntry(k, (x as num).toDouble()));
      rates[ph] = PhaseRates(
        p,
        (v['wide_per_ball'] as num).toDouble(),
        (v['noball_per_ball'] as num).toDouble(),
        (v['bye_runs_per_ball'] as num).toDouble(),
      );
    });
    final cal = (calibration[format] ?? <String, dynamic>{}) as Map<String, dynamic>;
    double c(String k, double d) => ((cal[k] ?? d) as num).toDouble();
    final state = <String, (double, double)>{};
    ((cal['state'] ?? <String, dynamic>{}) as Map<String, dynamic>).forEach((k, v) {
      final l = v as List;
      state[k] = ((l[0] as num).toDouble(), (l[1] as num).toDouble());
    });
    return BallModel._(
      format,
      means,
      rates,
      c('wicket_scale', 1),
      c('run_scale', 1),
      c('player_weight', 1),
      c('pitch_spread', 0.12),
      state,
    );
  }

  double _factor(double value, double mean) => math.pow(value / mean, playerWeight).toDouble();

  /// Expected batter runs per ball at normal intent in a phase (used by the AI coach).
  double expectedRpb(String phase) {
    final p = rates[phase]!.p;
    var s = 0.0;
    for (final r in runOutcomes) {
      s += r * (p['$r'] ?? 0);
    }
    return s;
  }

  BallProbs probabilities(
    String phase,
    Player batter,
    Player bowler,
    int aggression,
    FieldPreset field,
    bool freeHit,
    (double, double) pitch,
    (int, int)? gameState, {
    (double, double) extra = (1.0, 1.0),
  }) {
    final base = rates[phase]!.p;
    final (fW, fR) = fieldEffect[field]!;
    final (aW, aR) = aggressionEffect[freeHit ? math.min(5, aggression + 1) : aggression]!;
    final (sW, sR) = gameState == null
        ? (1.0, 1.0)
        : (state[stateKey(gameState.$1, phase, gameState.$2)] ?? (1.0, 1.0));
    final wMult =
        _factor(batter.opb, means.opb) *
        _factor(bowler.wpb, means.wpb) *
        fW *
        aW *
        wicketScale *
        pitch.$2 *
        sW *
        extra.$1;
    final pWicket = freeHit ? 0.0 : math.min(0.35, base['wicket']! * wMult);
    final pRunOut = base['run_out']!;
    final rest = 1 - pWicket - pRunOut;
    final runBase = <int, double>{for (final r in runOutcomes) r: base['$r']!};
    final tot = runBase.values.fold(0.0, (a, b) => a + b);
    runBase.updateAll((k, v) => v / tot);
    var expBase = 0.0;
    runBase.forEach((r, v) => expBase += r * v);
    final rMult =
        _factor(batter.rpb, means.rpb) *
        _factor(bowler.crpb, means.crpb) *
        fR *
        aR *
        runScale *
        pitch.$1 *
        sR *
        extra.$2;
    final target = math.min(5.5, expBase * rMult);
    final dist = tilt(runBase, target);
    return BallProbs(dist.map((r, v) => MapEntry(r, rest * v)), pWicket, pRunOut);
  }

  /// Exponentially tilt a run distribution so its mean equals [target].
  static Map<int, double> tilt(Map<int, double> dist, double target) {
    var lo = -5.0, hi = 5.0;
    late Map<int, double> w;
    late double z;
    for (var i = 0; i < 60; i++) {
      final t = (lo + hi) / 2;
      w = dist.map((r, v) => MapEntry(r, v * math.exp(t * r)));
      z = w.values.fold(0.0, (a, b) => a + b);
      var mean = 0.0;
      w.forEach((r, x) => mean += r * x);
      mean /= z;
      if (mean < target) {
        lo = t;
      } else {
        hi = t;
      }
    }
    return w.map((r, x) => MapEntry(r, x / z));
  }

  PhaseRates extras(String phase) => rates[phase]!;
}

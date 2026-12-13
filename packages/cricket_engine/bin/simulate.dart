// Plays many computer-vs-computer matches and prints scoring numbers, to check the
// Dart engine against the Python reference and real matches.
// Usage: dart run bin/simulate.dart T20I 2000
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:cricket_engine/cricket_engine.dart';

Map<String, dynamic> _json(String path) => jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

void main(List<String> args) {
  final fmt = args.isNotEmpty ? args[0] : 'T20I';
  final n = args.length > 1 ? int.parse(args[1]) : 1000;
  final pack = _json('assets/player_pack.json');
  final base = _json('assets/base_rates.json');
  final cal = _json('assets/calibration.json');
  final squads = loadSquads(fmt, pack);
  final model = BallModel(fmt, squads.means, base, cal);
  final rules = formats[fmt]!;
  final xis = {for (final k in nations) k: pickXi(squads.byNation[k]!, rules.wicketCost)};
  final fixtures = (base['formats'][fmt]['fixtures'] as Map<String, dynamic>);
  final pairs = fixtures.keys.map((k) => k.split('|')).toList();
  final weights = fixtures.values.map((v) => (v as num).toDouble()).toList();
  final totalW = weights.fold(0.0, (a, b) => a + b);
  final rng = math.Random(7);
  List<String> pick() {
    var u = rng.nextDouble() * totalW;
    for (var i = 0; i < pairs.length; i++) {
      u -= weights[i];
      if (u <= 0) return rng.nextBool() ? pairs[i] : pairs[i].reversed.toList();
    }
    return pairs.last;
  }

  final totals = <int>[], wkts = <int>[];
  final phase = {'powerplay': 0, 'middle': 0, 'death': 0};
  var chaseWins = 0, decided = 0;
  for (var i = 0; i < n; i++) {
    final p = pick();
    final m = Match(fmt, p[0], xis[p[0]]!, p[1], xis[p[1]]!, model, seed: 1000 + i).playAll();
    final f = m.innings[0];
    totals.add(f.runs);
    wkts.add(f.wickets);
    f.phaseRuns.forEach((k, v) => phase[k] = phase[k]! + v);
    if (m.winner != null) {
      decided++;
      if (m.winner == m.innings[1].batting) chaseWins++;
    }
  }
  // nation strength with every pairing equally likely
  final wins = {for (final k in nations) k: 0}, games = {for (final k in nations) k: 0};
  for (var i = 0; i < n; i++) {
    final a = nations[rng.nextInt(nations.length)];
    var b = a;
    while (b == a) {
      b = nations[rng.nextInt(nations.length)];
    }
    final m = Match(fmt, a, xis[a]!, b, xis[b]!, model, seed: 500000 + i).playAll();
    games[a] = games[a]! + 1;
    games[b] = games[b]! + 1;
    if (m.winner != null) wins[m.winner!] = wins[m.winner!]! + 1;
  }
  final mean = totals.reduce((a, b) => a + b) / n;
  final sd = math.sqrt(totals.map((t) => (t - mean) * (t - mean)).reduce((a, b) => a + b) / n);
  final out = {
    'format': fmt,
    'matches': n,
    'mean': double.parse(mean.toStringAsFixed(1)),
    'sd': double.parse(sd.toStringAsFixed(1)),
    'mean_wickets': double.parse((wkts.reduce((a, b) => a + b) / n).toStringAsFixed(2)),
    'all_out_pct': double.parse((100 * wkts.where((w) => w >= 10).length / n).toStringAsFixed(1)),
    'phase_mean_runs': phase.map((k, v) => MapEntry(k, double.parse((v / n).toStringAsFixed(1)))),
    'chasing_win_pct': double.parse((100 * chaseWins / decided).toStringAsFixed(1)),
    'win_pct_by_nation': wins.map(
      (k, v) => MapEntry(k, double.parse((100 * v / math.max(1, games[k]!)).toStringAsFixed(1))),
    ),
  };
  print(jsonEncode(out));
}

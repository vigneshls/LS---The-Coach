// Plays every nation against every other (best XIs, computer coaches) and prints win rates.
// Usage: dart run tool/strength_probe.dart PACK_JSON [games per pair]
import 'dart:convert';
import 'dart:io';

import 'package:cricket_engine/cricket_engine.dart';

Map<String, dynamic> _json(String p) => jsonDecode(File(p).readAsStringSync()) as Map<String, dynamic>;

void main(List<String> args) {
  final pack = _json(args.isNotEmpty ? args[0] : 'assets/player_pack.json');
  final n = args.length > 1 ? int.parse(args[1]) : 30;
  final base = _json('assets/base_rates.json');
  final cal = _json('assets/calibration.json');
  const nations = [
    'India', 'Australia', 'England', 'South Africa', 'New Zealand', 'Pakistan', 'Sri Lanka', 'West Indies',
    'Bangladesh', 'Afghanistan',
  ];
  for (final fmt in ['T20I', 'ODI']) {
    final s = loadSquads(fmt, pack);
    final m = BallModel(fmt, s.means, base, cal);
    final w = formats[fmt]!.wicketCost;
    final xi = {for (final t in nations) t: pickXi(s.byNation[t]!, w)};
    final wins = <String, double>{}, games = <String, int>{};
    var seed = 1;
    for (final a in nations) {
      for (final b in nations) {
        if (a == b) continue;
        for (var i = 0; i < n; i++) {
          final r = Match(fmt, a, xi[a]!, b, xi[b]!, m, seed: seed++).playAll();
          for (final t in [a, b]) {
            games[t] = (games[t] ?? 0) + 1;
            wins[t] = (wins[t] ?? 0) + (r.winner == t ? 1 : (r.winner == null ? 0.5 : 0));
          }
        }
      }
    }
    final order = nations.toList()..sort((x, y) => (wins[y]! / games[y]!).compareTo(wins[x]! / games[x]!));
    stdout.writeln('$fmt: ${order.map((t) => '$t ${(100 * wins[t]! / games[t]!).round()}').join(', ')}');
  }
}

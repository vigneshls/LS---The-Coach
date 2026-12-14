import 'dart:convert';
import 'dart:io';

import 'package:cricket_engine/cricket_engine.dart';

void main(List<String> args) {
  final pack = jsonDecode(File(args[0]).readAsStringSync()) as Map<String, dynamic>;
  final fmt = args[1];
  final s = loadSquads(fmt, pack);
  final w = formats[fmt]!.wicketCost;
  final mn = s.means;
  for (final t in args.skip(2)) {
    final xi = pickXi(s.byNation[t]!, w);
    double bat = 0, bowl = 0;
    stdout.writeln('== $t');
    for (final p in xi) {
      stdout.writeln('  ${p.name.padRight(22)} bat ${p.batRating} sr ${(100 * p.rpb).toStringAsFixed(0)} bpd ${(1 / p.opb).toStringAsFixed(0)}'
          ' | bowl ${p.bowlRating} econ ${(6 * p.crpb).toStringAsFixed(2)} sr ${(1 / p.wpb).toStringAsFixed(0)} caps ${p.caps}');
    }
    final top = xi.take(7);
    bat = top.map((p) => p.rpb / mn.rpb - w * (p.opb - mn.opb) / mn.rpb).reduce((a, b) => a + b) / 7;
    final bw = xi.where((p) => p.bowls).toList()..sort((a, b) => b.bowlRating.compareTo(a.bowlRating));
    bowl = bw.take(5).map((p) => (w * p.wpb - p.crpb)).reduce((a, b) => a + b) / 5;
    stdout.writeln('  top7 bat index ${bat.toStringAsFixed(3)}   top5 bowl value ${bowl.toStringAsFixed(4)}');
  }
}

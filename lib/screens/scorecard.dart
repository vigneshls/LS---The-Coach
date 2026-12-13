import 'package:cricket_engine/cricket_engine.dart';
import 'package:material_ui/material_ui.dart';

class ScorecardScreen extends StatelessWidget {
  const ScorecardScreen({super.key, required this.match, this.captains = const {}});
  final Match match;

  /// Team name to captain's player id.
  final Map<String, String> captains;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Scorecard')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final inn in match.innings) ...[
            Text('${inn.batting} ${inn.runs}/${inn.wickets} (${inn.overText} overs)', style: t.titleLarge),
            const SizedBox(height: 8),
            Table(
              columnWidths: const {0: FlexColumnWidth(3), 1: FlexColumnWidth(1), 2: FlexColumnWidth(1)},
              children: [
                const TableRow(children: [Text('Batter'), Text('Runs'), Text('Balls')]),
                for (final p in inn.order)
                  if (inn.batterBalls.containsKey(p.id) || inn.out.contains(p.id))
                    TableRow(
                      children: [
                        Text(
                          p.name +
                              (captains[inn.batting] == p.id ? ' (c)' : '') +
                              (inn.out.contains(p.id) ? '' : ' (not out)'),
                        ),
                        Text('${inn.batterRuns[p.id] ?? 0}'),
                        Text('${inn.batterBalls[p.id] ?? 0}'),
                      ],
                    ),
              ],
            ),
            const SizedBox(height: 12),
            Table(
              columnWidths: const {
                0: FlexColumnWidth(3),
                1: FlexColumnWidth(1),
                2: FlexColumnWidth(1),
                3: FlexColumnWidth(1),
              },
              children: [
                const TableRow(children: [Text('Bowler'), Text('Overs'), Text('Runs'), Text('Wkts')]),
                for (final p in match.teams[inn.bowling]!)
                  if (inn.bowlerOvers.containsKey(p.id))
                    TableRow(
                      children: [
                        Text(p.name),
                        Text('${inn.bowlerOvers[p.id]}'),
                        Text('${inn.bowlerRuns[p.id] ?? 0}'),
                        Text('${inn.bowlerWkts[p.id] ?? 0}'),
                      ],
                    ),
              ],
            ),
            const SizedBox(height: 24),
          ],
          if (match.finished) Text(match.result, style: t.titleMedium),
        ],
      ),
    );
  }
}

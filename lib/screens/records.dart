import 'package:cricket_engine/cricket_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../game_data.dart';

/// Career stats and records from the matches you coached, per format.
class RecordsScreen extends StatelessWidget {
  const RecordsScreen({super.key, required this.data});
  final GameData data;

  static const _formats = ['T20I', 'ODI', 'Test'];

  @override
  Widget build(BuildContext context) {
    final book = data.profile.career;
    return DefaultTabController(
      length: _formats.length,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Records & career stats'),
          bottom: TabBar(
            tabs: [for (final f in _formats) Tab(key: Key('records_$f'), text: formatNames[f])],
          ),
        ),
        body: TabBarView(
          children: [for (final f in _formats) _FormatRecords(book: book, format: f, data: data)],
        ),
      ),
    );
  }
}

class _FormatRecords extends StatelessWidget {
  const _FormatRecords({required this.book, required this.format, required this.data});
  final CareerBook book;
  final String format;
  final GameData data;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final all = book.format(format).values.toList();
    final recs = book.records[format] ?? const {};
    if (all.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'No ${formatNames[format]} matches yet. Every match you coach to the end, and every one '
            'the computer plays for you, adds to these stats.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    final bats = [...all]..sort((a, b) => b.runs.compareTo(a.runs));
    final bowls = all.where((r) => r.ballsBowled > 0).toList()
      ..sort(
        (a, b) => b.wickets != a.wickets ? b.wickets.compareTo(a.wickets) : a.runsConceded.compareTo(b.runsConceded),
      );
    String f1(double? v) => v == null ? '-' : v.toStringAsFixed(1);
    TableRow head(List<String> cells) => TableRow(
      children: [
        for (final c in cells)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(c, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
          ),
      ],
    );
    TableRow row(List<String> cells) => TableRow(
      children: [
        for (final (i, c) in cells.indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Text(
              c,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: i == 0 ? 13 : 12),
            ),
          ),
      ],
    );
    const widths = {0: FlexColumnWidth(3.2)};
    return ListView(
      key: Key('records_list_$format'),
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          '${book.matchesPlayed} matches recorded in all formats · season ${data.profile.development.season}',
          style: t.bodySmall,
        ),
        const SizedBox(height: 12),
        Text('Records', style: t.titleMedium),
        for (final e in CareerBook.recordNames.entries)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(e.value),
            subtitle: Text(recs[e.key]?.text ?? 'Not set yet'),
          ),
        const SizedBox(height: 8),
        Text('Most runs', style: t.titleMedium),
        Table(
          columnWidths: widths,
          children: [
            head(['Batter', 'M', 'Runs', 'HS', 'Avg', 'SR']),
            for (final r in bats.take(10))
              row([
                '${r.name} (${r.nation})',
                '${r.matches}',
                '${r.runs}',
                r.highText,
                f1(r.average),
                f1(r.strikeRate),
              ]),
          ],
        ),
        const SizedBox(height: 16),
        Text('Most wickets', style: t.titleMedium),
        Table(
          columnWidths: widths,
          children: [
            head(['Bowler', 'M', 'Wkts', 'Best', 'Avg', 'Econ']),
            for (final r in bowls.take(10))
              row([
                '${r.name} (${r.nation})',
                '${r.matches}',
                '${r.wickets}',
                r.best,
                f1(r.bowlingAverage),
                r.economy == null ? '-' : r.economy!.toStringAsFixed(2),
              ]),
          ],
        ),
      ],
    );
  }
}

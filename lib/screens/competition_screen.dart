import 'package:cricket_engine/cricket_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../session.dart';
import 'match_screen.dart';
import 'name_squad.dart';
import 'saves.dart';
import 'squad.dart';

/// The hub of a series or tournament: your next match, the fixtures and the table.
/// Computer-v-computer fixtures are played automatically up to your next match.
class CompetitionScreen extends StatefulWidget {
  const CompetitionScreen({super.key, required this.session, this.resumeMatch = false});
  final GameSession session;

  /// Opens the match under way straight after this screen appears (from Continue or Load).
  final bool resumeMatch;

  @override
  State<CompetitionScreen> createState() => _CompetitionScreenState();
}

class _CompetitionScreenState extends State<CompetitionScreen> {
  GameSession get s => widget.session;
  Competition get comp => s.comp!;

  @override
  void initState() {
    super.initState();
    _advance();
    if (widget.resumeMatch && s.match != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openMatch());
    }
  }

  void _advance() {
    if (s.match != null) return;
    s.playToYourMatch();
    s.endSeasonIfDone();
    s.autosave();
  }

  Future<void> _openMatch() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => MatchScreen(session: s)));
    if (!mounted) return;
    setState(_advance);
  }

  Future<void> _play(Fixture f) async {
    final opp = f.a == comp.you ? f.b : f.a;
    s.fixtureId = f.id;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SquadScreen(session: s, format: comp.format, you: comp.you, opponent: opp),
      ),
    );
    if (!mounted) return;
    setState(_advance);
  }

  List<String> get _injuries => [
    for (final p in s.squadFor(comp.format, comp.you))
      if (!s.fitness.available(p.id)) '${p.name} (out ${s.fitness.out[p.id]})',
  ];

  String _name(String id) => s.poolFor(comp.format, comp.you).where((p) => p.id == id).firstOrNull?.name ?? id;

  /// Leading run-scorers and wicket-takers, and the player of the series once it is over.
  List<Widget> _statsSection(ThemeData t) {
    final (runs, wkts) = comp.leaders();
    if (runs.isEmpty && wkts.isEmpty) return const [];
    final awards = comp.awards;
    final pos = comp.playerOfSeries;
    String star(PlayerLine l) => (awards[l.id] ?? 0) > 0 ? ' · ${awards[l.id]}x player of the match' : '';
    Widget line(String text, PlayerLine l) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Text(
        text,
        style: TextStyle(fontWeight: l.team == comp.you ? FontWeight.w700 : FontWeight.w400, fontSize: 13),
      ),
    );
    return [
      if (pos != null) ...[
        const SizedBox(height: 12),
        Card(
          key: const Key('player_of_series'),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Text(
              'Player of the ${comp.kind == CompetitionKind.series ? 'series' : 'tournament'}: '
              '${pos.name} (${pos.team}) · ${pos.runs} runs, ${pos.wickets} wickets',
              style: t.textTheme.titleSmall,
            ),
          ),
        ),
      ],
      const SizedBox(height: 16),
      Text('Most runs', style: t.textTheme.titleSmall, key: const Key('most_runs')),
      for (final l in runs)
        line(
          '${l.name} (${l.team}) · ${l.runs} ${l.runs == 1 ? 'run' : 'runs'} in ${l.innings} inns, SR '
          '${l.balls == 0 ? '-' : (100 * l.runs / l.balls).toStringAsFixed(0)}${star(l)}',
          l,
        ),
      const SizedBox(height: 10),
      Text('Most wickets', style: t.textTheme.titleSmall, key: const Key('most_wickets')),
      for (final l in wkts)
        line(
          '${l.name} (${l.team}) · ${l.wickets} ${l.wickets == 1 ? 'wkt' : 'wkts'} for ${l.conceded}, econ '
          '${l.overs == 0 ? '-' : (l.conceded / l.overs).toStringAsFixed(1)}${star(l)}',
          l,
        ),
    ];
  }

  /// Your locked squad, with a way to replace an injured player from outside it.
  Widget _squadSection(ThemeData t) {
    final squad = s.squadFor(comp.format, comp.you);
    final mine = s.replacements.where((r) => r.team == comp.you).toList();
    final hurt = squad.any((p) => !s.fitness.available(p.id));
    return ExpansionTile(
      key: Key('squad_panel_$hurt'),
      tilePadding: EdgeInsets.zero,
      initiallyExpanded: hurt,
      title: Text('Your squad · ${squad.length} (locked)', style: t.textTheme.titleSmall),
      subtitle: hurt ? const Text('An injured player can be replaced from outside the squad.') : null,
      children: [
        for (final p in squad)
          PlayerTile(
            key: Key('squad_${p.id}'),
            player: p,
            note: [
              if (!s.fitness.available(p.id)) 'Injured, out ${s.fitness.out[p.id]}',
              ?s.fitness.label(p.id),
            ].join(' · ').ifEmpty,
            trailing: !s.fitness.available(p.id) && s.match == null && !comp.finished
                ? OutlinedButton(
                    key: Key('replace_${p.id}'),
                    onPressed: () async {
                      if (await showReplacementSheet(context, s, p) && mounted) setState(() {});
                    },
                    child: const Text('Replace'),
                  )
                : null,
          ),
        for (final r in mine)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('Replacement: ${_name(r.into)} came in for ${_name(r.out)}', style: t.textTheme.bodySmall),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final next = comp.next;
    final mine = next != null && next.involves(comp.you);
    final series = comp.kind == CompetitionKind.series;
    return Scaffold(
      appBar: AppBar(
        title: Text(comp.name),
        actions: [
          IconButton(
            key: const Key('save_button'),
            tooltip: 'Save game',
            icon: const Icon(Icons.save_outlined),
            onPressed: () => showSaveSheet(context, s),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    comp.finished
                        ? comp.outcome ?? 'Finished'
                        : s.match != null
                        ? 'Match under way'
                        : mine
                        ? 'Next: ${next.a} v ${next.b} · ${next.stage}'
                        : comp.youAreOut
                        ? '${comp.you} are out. The rest can be played out.'
                        : 'Waiting for the next round',
                    key: const Key('comp_status'),
                    style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text('${formatNames[comp.format]} · ${series ? comp.seriesLine : '${comp.teams.length} teams'}'),
                  const SizedBox(height: 12),
                  if (s.match != null)
                    FilledButton(
                      key: const Key('resume_match'),
                      onPressed: _openMatch,
                      child: const Text('Resume match'),
                    )
                  else if (mine) ...[
                    FilledButton(
                      key: const Key('play_fixture'),
                      onPressed: () => _play(next),
                      child: const Text('Coach this match'),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      key: const Key('sim_fixture'),
                      onPressed: () => setState(() {
                        s.simulateYourMatch();
                        _advance();
                      }),
                      child: const Text('Auto play this match'),
                    ),
                  ] else if (!comp.finished)
                    OutlinedButton(
                      key: const Key('play_out'),
                      onPressed: () => setState(() {
                        s.playOutRest();
                        s.endSeasonIfDone();
                        s.autosave();
                      }),
                      child: const Text('Play out the rest'),
                    ),
                ],
              ),
            ),
          ),
          if (s.seasonNews.isNotEmpty) ...[
            const SizedBox(height: 12),
            Card(
              key: const Key('season_news'),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.seasonNews.first, style: t.textTheme.titleSmall),
                    for (final l in s.seasonNews.skip(1)) Text(l),
                  ],
                ),
              ),
            ),
          ],
          if (_injuries.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Your injuries: ${_injuries.join(', ')}', key: const Key('injury_news')),
          ],
          if (!series)
            for (final g in comp.groupNames) ...[
              const SizedBox(height: 16),
              Text(g, style: t.textTheme.titleSmall),
              _Table(rows: comp.table(g), you: comp.you),
            ],
          ..._statsSection(t),
          const SizedBox(height: 16),
          Text('Fixtures', style: t.textTheme.titleSmall),
          for (final f in comp.fixtures)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(
                f.a.isEmpty ? '${f.stage}: to be decided' : '${f.stage}: ${f.a} v ${f.b}',
                style: TextStyle(fontWeight: f.involves(comp.you) ? FontWeight.w800 : FontWeight.w400),
              ),
              subtitle: f.result == null ? null : Text(f.result!.text),
            ),
          if (s.squads[comp.you] != null) _squadSection(t),
        ],
      ),
    );
  }
}

class _Table extends StatelessWidget {
  const _Table({required this.rows, required this.you});
  final List<Standing> rows;
  final String you;

  @override
  Widget build(BuildContext context) {
    TextStyle st(Standing r) => TextStyle(fontWeight: r.team == you ? FontWeight.w800 : FontWeight.w400, fontSize: 13);
    Widget cell(String s, Standing? r, {bool left = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Text(
        s,
        textAlign: left ? TextAlign.left : TextAlign.right,
        style: r == null ? const TextStyle(fontWeight: FontWeight.w700, fontSize: 12) : st(r),
      ),
    );
    return Table(
      columnWidths: const {0: FlexColumnWidth(3)},
      children: [
        TableRow(
          children: [
            cell('Team', null, left: true),
            cell('P', null),
            cell('W', null),
            cell('L', null),
            cell('Pts', null),
            cell('NRR', null),
          ],
        ),
        for (final r in rows)
          TableRow(
            children: [
              cell(r.team, r, left: true),
              cell('${r.played}', r),
              cell('${r.won}', r),
              cell('${r.lost}', r),
              cell('${r.points}', r),
              cell('${r.nrr >= 0 ? '+' : ''}${r.nrr.toStringAsFixed(2)}', r),
            ],
          ),
      ],
    );
  }
}

extension on String {
  String? get ifEmpty => isEmpty ? null : this;
}

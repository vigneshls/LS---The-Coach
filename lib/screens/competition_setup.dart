import 'dart:math' as math;

import 'package:cricket_engine/cricket_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../game_data.dart';
import '../session.dart';
import 'name_squad.dart';

/// Pick a bilateral series (any format, 1 to 5 matches) or one of the tournaments, with your own
/// choice of teams.
class CompetitionSetupScreen extends StatefulWidget {
  const CompetitionSetupScreen({super.key, required this.data});
  final GameData data;

  @override
  State<CompetitionSetupScreen> createState() => _CompetitionSetupScreenState();
}

class _CompetitionSetupScreenState extends State<CompetitionSetupScreen> {
  String kind = 'series'; // or a tournament id
  String format = 'ODI';
  String you = 'India';
  String opponent = 'Australia';
  int matches = 3;
  Set<String> teams = {};

  CompetitionDef? get def => kind == 'series' ? null : tournamentById(kind);

  void _pick(String k) {
    setState(() {
      kind = k;
      final d = def;
      if (d != null) {
        format = d.formatOptions.first;
        teams = {...d.defaultTeams};
        if (!teams.contains(you)) you = d.defaultTeams.first;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final d = def;
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Series & tournaments')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('What to play', style: t.textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                key: const Key('kind_series'),
                label: const Text('Series (1–5 matches)'),
                selected: kind == 'series',
                onSelected: (_) => _pick('series'),
              ),
              for (final x in tournaments)
                ChoiceChip(
                  key: Key('kind_${x.id}'),
                  label: Text(x.name),
                  selected: kind == x.id,
                  onSelected: (_) => _pick(x.id),
                ),
            ],
          ),
          if (d != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(d.blurb, style: t.textTheme.bodySmall),
            ),
          const SizedBox(height: 20),
          Text('Format', style: t.textTheme.titleSmall),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: [
              for (final f in d?.formatOptions ?? const ['T20I', 'ODI', 'Test'])
                ButtonSegment(value: f, label: Text(formatNames[f]!)),
            ],
            selected: {format},
            onSelectionChanged: (s) => setState(() => format = s.first),
          ),
          const SizedBox(height: 20),
          if (d == null) ..._seriesFields() else ..._tournamentFields(d),
          const SizedBox(height: 24),
          FilledButton(
            key: const Key('start_competition'),
            onPressed: _error == null ? _start : null,
            child: const Text('Start'),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!, style: TextStyle(color: t.colorScheme.error)),
            ),
        ],
      ),
    );
  }

  String? get _error {
    final d = def;
    if (d == null) return you == opponent ? 'Pick two different sides.' : null;
    if (!teams.contains(you)) return 'Your side must be in the tournament.';
    if (teams.length < d.minTeams || teams.length > d.maxTeams) {
      return d.minTeams == d.maxTeams
          ? 'Pick exactly ${d.minTeams} teams.'
          : 'Pick ${d.minTeams} to ${d.maxTeams} teams (now ${teams.length}).';
    }
    return null;
  }

  List<Widget> _seriesFields() => [
    _nation(
      'You coach',
      you,
      (v) => setState(() {
        you = v;
        if (opponent == v) opponent = nations.firstWhere((n) => n != v);
      }),
    ),
    const SizedBox(height: 16),
    _nation('Opponent', opponent, (v) => setState(() => opponent = v), exclude: you),
    const SizedBox(height: 20),
    Text('Matches in the series', style: Theme.of(context).textTheme.titleSmall),
    const SizedBox(height: 8),
    SegmentedButton<int>(
      segments: [for (var n = 1; n <= 5; n++) ButtonSegment(value: n, label: Text('$n'))],
      selected: {matches},
      onSelectionChanged: (s) => setState(() => matches = s.first),
    ),
  ];

  List<Widget> _tournamentFields(CompetitionDef d) => [
    _nation(
      'You coach',
      you,
      (v) => setState(() {
        you = v;
        teams.add(v);
      }),
      only: teams.isEmpty ? null : teams.toList(),
    ),
    const SizedBox(height: 16),
    Text(
      d.minTeams == d.maxTeams ? 'Teams (pick ${d.minTeams})' : 'Teams (pick ${d.minTeams} to ${d.maxTeams})',
      style: Theme.of(context).textTheme.titleSmall,
    ),
    for (final n in nations)
      CheckboxListTile(
        key: Key('team_$n'),
        dense: true,
        title: Text(n),
        value: teams.contains(n),
        onChanged: n == you ? null : (v) => setState(() => v == true ? teams.add(n) : teams.remove(n)),
      ),
  ];

  Widget _nation(String label, String value, ValueChanged<String> onChanged, {String? exclude, List<String>? only}) {
    final items = [
      for (final n in only ?? nations)
        if (n != exclude) n,
    ];
    return DropdownButtonFormField<String>(
      key: ValueKey('$label|$value|$exclude|${items.length}'),
      initialValue: items.contains(value) ? value : items.first,
      decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
      items: [for (final n in items) DropdownMenuItem(value: n, child: Text(n))],
      onChanged: (v) => onChanged(v!),
    );
  }

  void _start() {
    final seed = math.Random().nextInt(1 << 30);
    final d = def;
    final comp = d == null
        ? Competition.series(format, you, opponent, matches, seed)
        : Competition.tournament(d, format, you, teams.toList(), seed);
    // nothing is saved until the squad is named and locked
    final s = GameSession(widget.data, comp: comp);
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => NameSquadScreen(session: s)));
  }
}

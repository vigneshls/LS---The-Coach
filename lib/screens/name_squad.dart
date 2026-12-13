import 'package:cricket_engine/cricket_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../session.dart';
import '../view/section.dart';
import 'competition_screen.dart';
import 'squad.dart';

/// Before a series or tournament starts: name your 15 from the nation's list. The squad is then
/// locked: every XI comes from it, and only an injury replacement can bring someone else in.
class NameSquadScreen extends StatefulWidget {
  const NameSquadScreen({super.key, required this.session});
  final GameSession session;

  @override
  State<NameSquadScreen> createState() => _NameSquadScreenState();
}

class _NameSquadScreenState extends State<NameSquadScreen> {
  GameSession get s => widget.session;
  Competition get comp => s.comp!;
  late final List<Player> pool;
  late final Set<String> picked;

  @override
  void initState() {
    super.initState();
    pool = List.of(s.poolFor(comp.format, comp.you))
      ..sort((a, b) => (b.batRating + b.bowlRating).compareTo(a.batRating + a.bowlRating));
    picked = {for (final p in pickSquad(pool, formats[comp.format]!.wicketCost)) p.id};
  }

  List<Player> get _squad => [
    for (final p in pool)
      if (picked.contains(p.id)) p,
  ];

  void _toggle(Player p) => setState(() {
    if (!picked.remove(p.id) && picked.length < tournamentSquadSize) picked.add(p.id);
  });

  @override
  Widget build(BuildContext context) {
    final squad = _squad;
    final error = validateSquad(squad, pool);
    final count = {
      for (final r in ['Batter', 'All-rounder', 'Bowler']) r: squad.where((p) => roleOf(p) == r).length,
    };
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text('${comp.you} squad · ${formatNames[comp.format]}')),
      body: ListView(
        children: [
          SectionHeader(
            'Your $tournamentSquadSize for ${comp.name} · ${squad.length} picked',
            hint:
                'Once you start, the squad is locked. Every XI comes from these $tournamentSquadSize. '
                'Someone from outside can only come in to replace an injured player.',
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              '${count['Batter']} batters · ${count['All-rounder']} all-rounders · ${count['Bowler']} bowlers',
              key: const Key('squad_mix'),
              style: t.textTheme.titleSmall,
            ),
          ),
          for (final p in pool)
            PlayerTile(
              key: Key('name_${p.id}'),
              player: p,
              note: p.caps > 0 ? '${p.caps} caps' : null,
              trailing: Checkbox(
                value: picked.contains(p.id),
                onChanged: picked.contains(p.id) || picked.length < tournamentSquadSize ? (_) => _toggle(p) : null,
              ),
            ),
          const SizedBox(height: 96),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(error, style: TextStyle(color: t.colorScheme.error)),
                ),
              FilledButton(
                key: const Key('lock_squad'),
                onPressed: error == null ? _lock : null,
                child: const Text('Lock squad and start'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _lock() {
    s.nameSquads(_squad);
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => CompetitionScreen(session: s)));
  }
}

/// Bring a player from outside the squad in for an injured one. Returns true when a change was made.
Future<bool> showReplacementSheet(BuildContext context, GameSession s, Player injured) async {
  final k = s.comp!;
  final options = s.replacementsFor(k.format, k.you)
    ..sort((a, b) => (b.batRating + b.bowlRating).compareTo(a.batRating + a.bowlRating));
  final into = await showModalBottomSheet<Player>(
    context: context,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: ListView(
          children: [
            SectionHeader(
              'Replace ${injured.name}',
              hint:
                  '${injured.name} leaves the squad for the rest of ${k.name} and cannot come back. '
                  'Pick who comes in.',
            ),
            if (options.isEmpty)
              const Padding(padding: EdgeInsets.all(16), child: Text('No fit player is left outside the squad.')),
            for (final p in options)
              PlayerTile(
                key: Key('replace_with_${p.id}'),
                player: p,
                note: p.caps > 0 ? '${p.caps} caps' : null,
                trailing: FilledButton(onPressed: () => Navigator.pop(context, p), child: const Text('Bring in')),
              ),
          ],
        ),
      ),
    ),
  );
  if (into == null) return false;
  s.replace(k.you, injured.id, into.id);
  return true;
}

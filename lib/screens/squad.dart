import 'package:cricket_engine/cricket_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../session.dart';
import 'match_screen.dart';

String roleOf(Player p) {
  if (p.bowls && p.batRating >= 60) return 'All-rounder';
  if (p.bowls) return 'Bowler';
  return 'Batter';
}

class PlayerTile extends StatelessWidget {
  const PlayerTile({super.key, required this.player, this.trailing, this.leading});
  final Player player;
  final Widget? trailing, leading;

  @override
  Widget build(BuildContext context) {
    final p = player;
    return ListTile(
      dense: true,
      leading: leading,
      title: Text(p.fictional ? '${p.name} (invented)' : p.name),
      subtitle: Text('${roleOf(p)} · Bat ${p.batRating}${p.bowls ? ' · Bowl ${p.bowlRating}' : ''}'),
      trailing: trailing,
    );
  }
}

class SquadScreen extends StatefulWidget {
  const SquadScreen({
    super.key,
    required this.session,
    required this.format,
    required this.you,
    required this.opponent,
  });
  final GameSession session;
  final String format, you, opponent;

  @override
  State<SquadScreen> createState() => _SquadScreenState();
}

class _SquadScreenState extends State<SquadScreen> {
  late final List<Player> squad;
  late List<Player> xi;

  @override
  void initState() {
    super.initState();
    squad = widget.session.data.squads(widget.format).byNation[widget.you]!;
    xi = pickXi(squad, formats[widget.format]!.wicketCost);
  }

  @override
  Widget build(BuildContext context) {
    final bench = squad.where((p) => !xi.contains(p)).toList();
    final error = validateXi(xi, squad);
    return Scaffold(
      appBar: AppBar(title: Text('${widget.you} XI · ${widget.format}')),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text(
                'Batting order (drag to reorder) · ${xi.length} of 11 · '
                '${xi.where((p) => p.bowls).length} bowlers',
              ),
            ),
          ),
          SliverReorderableList(
            itemCount: xi.length,
            onReorderItem: (a, b) => setState(() => xi.insert(b, xi.removeAt(a))),
            itemBuilder: (context, i) => Material(
              key: ValueKey(xi[i].id),
              child: PlayerTile(
                player: xi[i],
                leading: ReorderableDragStartListener(
                  index: i,
                  child: CircleAvatar(child: Text('${i + 1}')),
                ),
                trailing: IconButton(
                  tooltip: 'Drop from XI',
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: () => setState(() => xi.removeAt(i)),
                ),
              ),
            ),
          ),
          const SliverToBoxAdapter(
            child: Padding(padding: EdgeInsets.fromLTRB(16, 16, 16, 4), child: Text('Bench')),
          ),
          SliverList.list(
            children: [
              for (final p in bench)
                PlayerTile(
                  player: p,
                  trailing: IconButton(
                    tooltip: 'Add to XI',
                    icon: const Icon(Icons.add_circle_outline),
                    onPressed: xi.length >= 11 ? null : () => setState(() => xi.add(p)),
                  ),
                ),
            ],
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 96)),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ),
              FilledButton(
                key: const Key('start_match'),
                onPressed: error != null ? null : _start,
                child: const Text('Start match'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _start() {
    widget.session.startMatch(widget.format, widget.you, List.of(xi), widget.opponent);
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => MatchScreen(session: widget.session)));
  }
}

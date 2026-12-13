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
  const PlayerTile({super.key, required this.player, this.trailing, this.leading, this.note});
  final Player player;
  final Widget? trailing, leading;

  /// Form, injury or captaincy, after the ratings.
  final String? note;

  @override
  Widget build(BuildContext context) {
    final p = player;
    return ListTile(
      dense: true,
      leading: leading,
      title: Text(p.fictional ? '${p.name} (invented)' : p.name),
      subtitle: Text(
        '${roleOf(p)} · Bat ${p.batRating}${p.bowls ? ' · Bowl ${p.bowlRating}' : ''}${note == null ? '' : ' · $note'}',
      ),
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
  late String captain;

  GameSession get s => widget.session;

  @override
  void initState() {
    super.initState();
    squad = s.squadFor(widget.format, widget.you);
    xi = pickXi(s.availableFor(widget.format, widget.you), formats[widget.format]!.wicketCost);
    final saved = s.data.profile.captainOf(widget.you);
    captain = xi.any((p) => p.id == saved) ? saved! : defaultCaptain(xi).id;
  }

  String? _note(Player p) {
    final out = s.fitness.out[p.id] ?? 0;
    return [
      if (p.id == captain) 'Captain',
      if (out > 0) 'Injured, out $out more match${out == 1 ? '' : 'es'}',
      ?s.fitness.label(p.id),
    ].join(' · ').ifEmpty;
  }

  void _setCaptain(Player p) {
    setState(() => captain = p.id);
    s.data.profile.development.captains[widget.you] = p.id;
    s.data.profile.save();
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
                '${xi.where((p) => p.bowls).length} bowlers · tap the star to pick your captain',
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
                note: _note(xi[i]),
                leading: ReorderableDragStartListener(
                  index: i,
                  child: CircleAvatar(child: Text('${i + 1}')),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      key: Key('captain_${xi[i].id}'),
                      tooltip: 'Make captain',
                      icon: Icon(xi[i].id == captain ? Icons.star : Icons.star_border),
                      color: xi[i].id == captain ? const Color(0xFFE0A800) : null,
                      onPressed: () => _setCaptain(xi[i]),
                    ),
                    IconButton(
                      tooltip: 'Drop from XI',
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: () => setState(() {
                        final gone = xi.removeAt(i);
                        if (gone.id == captain && xi.isNotEmpty) captain = defaultCaptain(xi).id;
                      }),
                    ),
                  ],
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
                  note: _note(p),
                  trailing: IconButton(
                    tooltip: 'Add to XI',
                    icon: const Icon(Icons.add_circle_outline),
                    onPressed: xi.length >= 11 || !s.fitness.available(p.id) ? null : () => setState(() => xi.add(p)),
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
    widget.session.startMatch(widget.format, widget.you, List.of(xi), widget.opponent, captainId: captain);
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => MatchScreen(session: widget.session)));
  }
}

extension on String {
  String? get ifEmpty => isEmpty ? null : this;
}

import 'package:cricket_engine/cricket_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../session.dart';
import 'match_screen.dart';
import '../view/section.dart';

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

  /// Puts [p] from the bench into the XI at place [i], in the same batting position.
  void _replace(int i, Player p) {
    if (xi.contains(p) || !s.fitness.available(p.id)) return;
    setState(() {
      final gone = xi[i];
      xi[i] = p;
      if (gone.id == captain) captain = defaultCaptain(xi).id;
    });
  }

  Future<void> _pickWhoGoes(BuildContext context, Player p) async {
    final i = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text('Bring in ${p.name} for'),
        children: [
          for (var k = 0; k < xi.length; k++)
            SimpleDialogOption(
              key: Key('swap_out_${xi[k].id}'),
              onPressed: () => Navigator.pop(context, k),
              child: Text('${k + 1}. ${xi[k].name} · ${roleOf(xi[k])}'),
            ),
        ],
      ),
    );
    if (i != null && mounted) _replace(i, p);
  }

  Widget _benchTile(BuildContext context, Player p) {
    final fit = s.fitness.available(p.id);
    final tile = PlayerTile(
      player: p,
      note: _note(p),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            key: Key('swap_in_${p.id}'),
            tooltip: 'Swap into the XI',
            icon: const Icon(Icons.swap_vert),
            onPressed: !fit || xi.isEmpty ? null : () => _pickWhoGoes(context, p),
          ),
          IconButton(
            tooltip: 'Add to XI',
            icon: const Icon(Icons.add_circle_outline),
            onPressed: xi.length >= 11 || !fit ? null : () => setState(() => xi.add(p)),
          ),
        ],
      ),
    );
    if (!fit) return tile;
    return LongPressDraggable<Player>(
      key: Key('bench_${p.id}'),
      data: p,
      feedback: Material(
        elevation: 6,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.4, child: tile),
      child: tile,
    );
  }

  @override
  Widget build(BuildContext context) {
    final bench = squad.where((p) => !xi.contains(p)).toList();
    final error = validateXi(xi, squad);
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.you} XI · ${widget.format}'),
        actions: [
          TextButton.icon(
            key: const Key('scout'),
            style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
            onPressed: () => showScoutSheet(context, s, widget.format, widget.opponent),
            icon: const Icon(Icons.manage_search),
            label: const Text('Scout'),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: SectionHeader(
              'Batting order · ${xi.length} of 11 · ${xi.where((p) => p.bowls).length} bowlers',
              hint: 'Hold a player and drag to move them. Tap the star to pick your captain.',
            ),
          ),
          SliverReorderableList(
            itemCount: xi.length,
            // onReorderItem gives the place the player ends up at, already allowing for his removal
            onReorderItem: (a, b) => setState(() => xi.insert(b, xi.removeAt(a))),
            itemBuilder: (context, i) => ReorderableDelayedDragStartListener(
              key: ValueKey(xi[i].id),
              index: i,
              child: DragTarget<Player>(
                onWillAcceptWithDetails: (d) => !xi.contains(d.data) && s.fitness.available(d.data.id),
                onAcceptWithDetails: (d) => _replace(i, d.data),
                builder: (context, hovering, _) => Material(
                  key: Key('xi_${xi[i].id}'),
                  color: hovering.isEmpty ? null : Theme.of(context).colorScheme.secondaryContainer,
                  child: PlayerTile(
                    player: xi[i],
                    note: hovering.isEmpty ? _note(xi[i]) : 'Drop to replace with ${hovering.first!.name}',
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
            ),
          ),
          SliverToBoxAdapter(
            child: SectionHeader(
              'Bench · ${bench.length}',
              hint: 'Hold a player and drop them on an XI player to swap, or tap the swap button.',
            ),
          ),
          SliverList.list(children: [for (final p in bench) _benchTile(context, p)]),
          const SliverToBoxAdapter(child: SizedBox(height: 96)),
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

/// The opposition report before you pick your XI: their likely XI, the players to watch, and how
/// they have done in this series or tournament.
Future<void> showScoutSheet(BuildContext context, GameSession s, String format, String opponent) {
  final their = pickXi(s.availableFor(format, opponent), formats[format]!.wicketCost);
  final bats = [...their]..sort((a, b) => b.batRating.compareTo(a.batRating));
  final bowls = their.where((p) => p.bowls).toList()..sort((a, b) => b.bowlRating.compareTo(a.bowlRating));
  final hurt = [
    for (final p in s.squadFor(format, opponent))
      if (!s.fitness.available(p.id)) p.name,
  ];
  final k = s.comp;
  final results = [
    for (final f in k?.fixtures ?? const <Fixture>[])
      if (f.played && f.involves(opponent)) f.result!.text,
  ];
  final totals = k?.playerTotals ?? const <String, PlayerLine>{};
  String inComp(Player p) {
    final l = totals[p.id];
    if (l == null) return '';
    return [
          if (l.innings > 0) '${l.runs} ${l.runs == 1 ? 'run' : 'runs'}',
          if (l.wickets > 0) '${l.wickets} ${l.wickets == 1 ? 'wkt' : 'wkts'}',
        ].join(', ') +
        (l.innings > 0 || l.wickets > 0 ? ' this event' : '');
  }

  String note(Player p) => [?s.fitness.label(p.id), inComp(p)].where((x) => x.isNotEmpty).join(' · ');
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.8,
        child: ListView(
          key: const Key('scout_sheet'),
          children: [
            SectionHeader(
              'Scouting $opponent',
              hint: 'Their likely XI from their fit squad. Ratings run from 0 to 100.',
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'Danger batters: ${bats.take(3).map((p) => '${p.name} (${p.batRating})').join(', ')}\n'
                'Danger bowlers: ${bowls.take(3).map((p) => '${p.name} (${p.bowlRating})').join(', ')}'
                '${hurt.isEmpty ? '' : '\nInjured: ${hurt.join(', ')}'}'
                '${results.isEmpty ? '' : '\nSo far: ${results.join('; ')}'}',
                key: const Key('scout_summary'),
              ),
            ),
            const SectionHeader('Likely XI'),
            for (final p in their) PlayerTile(player: p, note: note(p).isEmpty ? null : note(p)),
          ],
        ),
      ),
    ),
  );
}

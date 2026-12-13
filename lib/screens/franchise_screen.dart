import 'package:cricket_engine/cricket_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../game_data.dart';
import '../session.dart';
import 'competition_screen.dart';
import 'saves.dart';
import 'squad.dart';

/// Pick one of the eight original franchises, then build its squad at the auction.
class FranchiseScreen extends StatelessWidget {
  const FranchiseScreen({super.key, required this.data});
  final GameData data;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Franchise league')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Eight T20 franchises buy real players at an auction, then play a league and semi-finals. '
            'Each side has 1,000 credits and needs 12 to 16 players, with at least 6 who bowl.',
          ),
          const SizedBox(height: 12),
          for (final f in franchises)
            Card(
              child: ListTile(
                key: Key('franchise_${f.short}'),
                leading: CircleAvatar(
                  backgroundColor: Color(f.primary),
                  child: Text(
                    f.short,
                    style: TextStyle(color: Color(f.secondary), fontWeight: FontWeight.w900, fontSize: 11),
                  ),
                ),
                title: Text(f.name),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  final seed = DateTime.now().millisecondsSinceEpoch % 1000000;
                  final s = GameSession(data, franchise: FranchiseSeason.start(data.allPlayers('T20I'), f.name, seed));
                  s.autosave();
                  Navigator.of(context)
                      .pushReplacement(MaterialPageRoute<void>(builder: (_) => AuctionScreen(session: s)));
                },
              ),
            ),
        ],
      ),
    );
  }
}

/// The auction: one player at a time. You bid, or let the lot go to the highest computer bid.
class AuctionScreen extends StatefulWidget {
  const AuctionScreen({super.key, required this.session});
  final GameSession session;

  @override
  State<AuctionScreen> createState() => _AuctionScreenState();
}

class _AuctionScreenState extends State<AuctionScreen> {
  GameSession get s => widget.session;
  FranchiseSeason get season => s.franchise!;
  Auction get a => season.auction;

  void _act(VoidCallback f) {
    setState(f);
    s.autosave();
  }

  void _startLeague() {
    s.comp = season.startLeague();
    s.autosave();
    Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => CompetitionScreen(session: s)));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final you = season.you;
    final mine = a.squad(you);
    final p = a.current;
    final next = a.yourNextBid;
    return Scaffold(
      appBar: AppBar(
        title: Text('Auction · $you'),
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
          Text(
            'Credits ${a.budget[you]} · squad ${mine.length} (need ${Auction.minSquad}–${Auction.maxSquad}) · '
            '${mine.where((x) => x.bowls).length} bowlers',
            key: const Key('auction_budget'),
            style: t.titleSmall,
          ),
          const SizedBox(height: 12),
          if (p != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Player ${a.lot + 1} of ${a.lots.length}', style: t.bodySmall),
                    Text(p.name, key: const Key('auction_player'), style: t.headlineSmall),
                    Text(
                      '${p.nation} · ${roleOf(p)} · Bat ${p.batRating}${p.bowls ? ' · Bowl ${p.bowlRating}' : ''} '
                      '· base price ${basePrice(p)}',
                    ),
                    const SizedBox(height: 12),
                    Text(
                      a.leader.isEmpty
                          ? 'No bid yet'
                          : a.leader == you
                          ? 'Your bid leads: ${a.price}'
                          : '${a.leader} lead at ${a.price}',
                      key: const Key('auction_status'),
                      style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      key: const Key('auction_bid'),
                      onPressed: next == null ? null : () => _act(a.bid),
                      child: Text(next == null ? 'A) You cannot bid more' : 'A) Bid $next'),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      key: const Key('auction_settle'),
                      onPressed: () => _act(a.settle),
                      child: Text(
                        a.leader == you
                            ? 'B) Sold to you: next player'
                            : a.leader.isEmpty
                            ? 'B) Pass: next player'
                            : 'B) Let it go: next player',
                      ),
                    ),
                    TextButton(
                      key: const Key('auction_auto'),
                      onPressed: () => _act(a.autoFinish),
                      child: const Text('C) Let the computer bid for you for the rest'),
                    ),
                  ],
                ),
              ),
            )
          else ...[
            Text('The auction is over.', style: t.titleMedium),
            const SizedBox(height: 8),
            FilledButton.icon(
              key: const Key('league_start'),
              icon: const Icon(Icons.emoji_events_outlined),
              label: const Text('Start the league'),
              onPressed: _startLeague,
            ),
          ],
          const SizedBox(height: 16),
          Text('Your squad', style: t.titleMedium),
          if (mine.isEmpty) const Text('Nobody yet.'),
          for (final x in mine)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(x.name),
              subtitle: Text('${x.nation} · ${roleOf(x)}'),
              trailing: Text('${a.paid[x.id] ?? ''}'),
            ),
          if (a.log.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Latest sales', style: t.titleMedium),
            for (final l in a.log.reversed.take(6)) Text(l, style: t.bodySmall),
          ],
        ],
      ),
    );
  }
}

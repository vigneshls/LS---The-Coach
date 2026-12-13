import 'package:cricket_engine/cricket_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../game_data.dart';
import '../session.dart';
import 'competition_setup.dart';
import 'editor.dart';
import 'franchise_screen.dart';
import 'match_screen.dart';
import 'records.dart';
import 'settings.dart';
import 'saves.dart';
import 'setup.dart';
import '../view/depth.dart';
import '../view/logo.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.data});
  final GameData data;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<SaveInfo?> auto = SaveStore.info(SaveStore.autoKey);

  Future<void> _go(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    if (mounted) {
      setState(() {
        auto = SaveStore.info(SaveStore.autoKey);
      });
    }
  }

  Future<void> _continue() async {
    final s = await SaveStore.load(SaveStore.autoKey, widget.data);
    if (s == null || !mounted) return;
    openSession(context, s);
    // refresh the Continue line when the player comes back
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (mounted) {
      setState(() {
        auto = SaveStore.info(SaveStore.autoKey);
      });
    }
  }

  /// The guided first match: a T20 where you win the toss.
  Future<void> _learn() async {
    final s = GameSession(widget.data);
    const you = 'India', them = 'Australia';
    final xi = pickXi(s.squadFor('T20I', you), formats['T20I']!.wicketCost);
    for (var seed = 1; seed < 200; seed++) {
      final c = s.startMatch('T20I', you, xi, them, seed: seed);
      if (c.tossPending) break;
    }
    await _go(MatchScreen(session: s, tutorial: true));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: IntrinsicHeight(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Spacer(flex: 2),
                      const Center(child: LsLogo(key: Key('logo'), size: 170)),
                      const SizedBox(height: 8),
                      Text(
                        'Coach a national side, over by over.',
                        style: t.textTheme.titleMedium,
                        textAlign: TextAlign.center,
                      ),
                      const Spacer(),
                      FutureBuilder<SaveInfo?>(
                        future: auto,
                        builder: (context, snap) {
                          final info = snap.data;
                          if (info == null) return const SizedBox.shrink();
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: FilledButton.icon(
                              key: const Key('continue'),
                              icon: const Icon(Icons.play_arrow),
                              label: Text('Continue: ${info.summary}', maxLines: 2, overflow: TextOverflow.ellipsis),
                              onPressed: _continue,
                            ),
                          );
                        },
                      ),
                      FilledButton.tonalIcon(
                        key: const Key('quick_match'),
                        icon: const Icon(Icons.sports_cricket),
                        label: const Text('Quick match'),
                        onPressed: () => _go(SetupScreen(data: widget.data)),
                      ),
                      const SizedBox(height: 10),
                      FilledButton.tonalIcon(
                        key: const Key('competitions'),
                        icon: const Icon(Icons.emoji_events_outlined),
                        label: const Text('Series & tournaments'),
                        onPressed: () => _go(CompetitionSetupScreen(data: widget.data)),
                      ),
                      const SizedBox(height: 10),
                      FilledButton.tonalIcon(
                        key: const Key('franchise'),
                        icon: const Icon(Icons.gavel_rounded),
                        label: const Text('Franchise league & auction'),
                        onPressed: () => _go(FranchiseScreen(data: widget.data)),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        key: const Key('load_game'),
                        icon: const Icon(Icons.folder_open),
                        label: const Text('Load game'),
                        onPressed: () => _go(LoadScreen(data: widget.data)),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          for (final (key, icon, label, onTap) in [
                            ('learn', Icons.school_outlined, 'Learn', _learn),
                            (
                              'records',
                              Icons.leaderboard_outlined,
                              'Records',
                              () => _go(RecordsScreen(data: widget.data)),
                            ),
                            ('editor', Icons.edit_outlined, 'Editor', () => _go(EditorScreen(data: widget.data))),
                            ('settings', Icons.tune, 'Settings', () => _go(SettingsScreen(data: widget.data))),
                          ])
                            Expanded(
                              child: _Small(
                                key: Key(key),
                                icon: icon,
                                label: label,
                                dot: key == 'learn' && !widget.data.profile.tutorialDone,
                                onTap: onTap,
                              ),
                            ),
                        ],
                      ),
                      const Spacer(),
                      Text(
                        'Player data: Cricsheet (cricsheet.org), Open Data Commons Attribution License 1.0. '
                        'Pack ${widget.data.packVersion}. Tournament names are original. Afghanistan players are invented for now.',
                        style: t.textTheme.bodySmall,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Small extends StatelessWidget {
  const _Small({super.key, required this.icon, required this.label, required this.onTap, this.dot = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool dot;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: Raised(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Badge(isLabelVisible: dot, smallSize: 8, child: Icon(icon)),
            const SizedBox(height: 2),
            Text(label, style: Theme.of(context).textTheme.labelSmall),
          ],
        ),
      ),
    ),
  );
}

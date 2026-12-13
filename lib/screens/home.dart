import 'package:material_ui/material_ui.dart';

import '../game_data.dart';
import '../session.dart';
import 'competition_setup.dart';
import 'saves.dart';
import 'setup.dart';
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

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              const Center(child: LsLogo(key: Key('logo'), size: 220)),
              const SizedBox(height: 8),
              Text('Coach a national side, over by over.', style: t.textTheme.titleMedium, textAlign: TextAlign.center),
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
              const SizedBox(height: 12),
              FilledButton.tonalIcon(
                key: const Key('competitions'),
                icon: const Icon(Icons.emoji_events_outlined),
                label: const Text('Series & tournaments'),
                onPressed: () => _go(CompetitionSetupScreen(data: widget.data)),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                key: const Key('load_game'),
                icon: const Icon(Icons.folder_open),
                label: const Text('Load game'),
                onPressed: () => _go(LoadScreen(data: widget.data)),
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
    );
  }
}

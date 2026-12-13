import 'package:cricket_engine/cricket_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../game_data.dart';
import '../view/sound_panel.dart';

/// Difficulty, the guided first match, and resetting what the game remembers.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.data});
  final GameData data;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  GameData get data => widget.data;

  @override
  Widget build(BuildContext context) {
    final p = data.profile;
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Difficulty', style: t.titleMedium),
          const SizedBox(height: 8),
          SegmentedButton<Difficulty>(
            key: const Key('difficulty'),
            segments: [
              for (final d in Difficulty.values)
                ButtonSegment(
                  value: d,
                  label: Text(difficultyNames[d]!, key: Key('difficulty_${d.name}')),
                ),
            ],
            selected: {p.difficulty},
            onSelectionChanged: (v) {
              setState(() => p.difficulty = v.first);
              p.save();
            },
          ),
          const SizedBox(height: 6),
          Text(difficultyHints[p.difficulty]!, key: const Key('difficulty_hint'), style: t.bodySmall),
          const SizedBox(height: 4),
          Text('It applies from your next match.', style: t.bodySmall),
          const Divider(height: 32),
          Text('Sound', style: t.titleMedium),
          const SoundSwitches(),
          const Divider(height: 32),
          ListTile(
            key: const Key('tutorial_reset'),
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.school_outlined),
            title: const Text('Show the guided first match again'),
            subtitle: Text(p.tutorialDone ? 'You finished or skipped it.' : 'It is on.'),
            onTap: () {
              setState(() => p.tutorialDone = false);
              p.save();
            },
          ),
          ListTile(
            key: const Key('reset_records'),
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.delete_outline),
            title: const Text('Clear career stats and records'),
            subtitle: const Text('Saved games, edits and development stay.'),
            onTap: () => _confirm('Clear all career stats and records?', () => p.career = CareerBook()),
          ),
          ListTile(
            key: const Key('reset_development'),
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.restart_alt),
            title: const Text('Reset player development and captains'),
            subtitle: Text('Back to season 1. Now: season ${p.development.season}.'),
            onTap: () => _confirm('Reset development and captains to season 1?', () {
              p.development = Development();
              data.refresh();
            }),
          ),
        ],
      ),
    );
  }

  Future<void> _confirm(String q, VoidCallback act) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(q),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep')),
          FilledButton(
            key: const Key('confirm_reset'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (yes != true) return;
    setState(act);
    await data.profile.save();
  }
}

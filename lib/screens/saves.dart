import 'package:material_ui/material_ui.dart';

import '../game_data.dart';
import '../session.dart';
import 'competition_screen.dart';
import 'franchise_screen.dart';
import 'match_screen.dart';

String _when(DateTime t) {
  final d = t.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.day}/${d.month} ${two(d.hour)}:${two(d.minute)}';
}

/// Opens the screen for a loaded game: the match if one is under way, else the competition hub.
void openSession(BuildContext context, GameSession s, {bool replace = false}) {
  final Widget screen = s.comp == null && s.match == null && s.franchise != null
      ? AuctionScreen(session: s)
      : s.comp != null && s.match == null
      ? CompetitionScreen(session: s)
      : s.comp != null
      ? CompetitionScreen(session: s, resumeMatch: true)
      : MatchScreen(session: s);
  final route = MaterialPageRoute<void>(builder: (_) => screen);
  replace ? Navigator.of(context).pushReplacement(route) : Navigator.of(context).push(route);
}

/// Bottom sheet with the three named save slots. Tapping one asks for a name and saves there.
Future<void> showSaveSheet(BuildContext context, GameSession session) async {
  final infos = await Future.wait([for (final k in SaveStore.slotKeys) SaveStore.info(k)]);
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    builder: (sheet) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const ListTile(
            title: Text('Save game', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
          for (final (i, k) in SaveStore.slotKeys.indexed)
            ListTile(
              key: Key('slot_${i + 1}'),
              leading: CircleAvatar(child: Text(String.fromCharCode(65 + i))),
              title: Text(infos[i]?.name ?? 'Empty slot ${i + 1}'),
              subtitle: Text(
                infos[i] == null ? 'Tap to save here' : '${infos[i]!.summary} · ${_when(infos[i]!.saved)}',
              ),
              onTap: () async {
                final name = await _askName(sheet, infos[i]?.name ?? 'Save ${i + 1}');
                if (name == null) return;
                await SaveStore.write(k, session, name);
                if (sheet.mounted) Navigator.pop(sheet);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Saved as "$name"')));
                }
              },
            ),
        ],
      ),
    ),
  );
}

Future<String?> _askName(BuildContext context, String initial) {
  final ctl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('Name this save'),
      content: TextField(key: const Key('save_name'), controller: ctl, autofocus: true, maxLength: 30),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('B) Cancel')),
        FilledButton(
          key: const Key('save_confirm'),
          onPressed: () => Navigator.pop(d, ctl.text.trim().isEmpty ? initial : ctl.text.trim()),
          child: const Text('A) Save'),
        ),
      ],
    ),
  );
}

/// The auto-save and the three slots, to load or delete.
class LoadScreen extends StatefulWidget {
  const LoadScreen({super.key, required this.data});
  final GameData data;

  @override
  State<LoadScreen> createState() => _LoadScreenState();
}

class _LoadScreenState extends State<LoadScreen> {
  late Future<List<SaveInfo?>> infos = _read();

  Future<List<SaveInfo?>> _read() =>
      Future.wait([SaveStore.info(SaveStore.autoKey), for (final k in SaveStore.slotKeys) SaveStore.info(k)]);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Load game')),
      body: FutureBuilder<List<SaveInfo?>>(
        future: infos,
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final list = snap.data!;
          final keys = [SaveStore.autoKey, ...SaveStore.slotKeys];
          return ListView(
            children: [
              for (final (i, info) in list.indexed)
                ListTile(
                  key: Key('load_${keys[i]}'),
                  enabled: info != null,
                  leading: Icon(i == 0 ? Icons.autorenew : Icons.save_outlined),
                  title: Text(info?.name ?? (i == 0 ? 'Auto-save (empty)' : 'Empty slot $i')),
                  subtitle: info == null ? null : Text('${info.summary} · ${_when(info.saved)}'),
                  trailing: info == null
                      ? null
                      : IconButton(
                          tooltip: 'Delete',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () async {
                            await SaveStore.clear(keys[i]);
                            setState(() {
                              infos = _read();
                            });
                          },
                        ),
                  onTap: info == null
                      ? null
                      : () async {
                          final s = await SaveStore.load(keys[i], widget.data);
                          if (s == null || !context.mounted) return;
                          s.autosave();
                          openSession(context, s, replace: true);
                        },
                ),
            ],
          );
        },
      ),
    );
  }
}

import 'package:cricket_engine/cricket_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../game_data.dart';
import '../profile.dart';
import '../view/scene.dart';

/// Change players' names and ratings, and each team's kit colours. Changes are saved on this phone
/// and used in every new match.
class EditorScreen extends StatefulWidget {
  const EditorScreen({super.key, required this.data});
  final GameData data;

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

const kitPalette = <int>[
  0xFF2563EB, 0xFF1E3A8A, 0xFF0EA5E9, 0xFF14B8A6, 0xFF16A34A, 0xFF14532D, //
  0xFFF2C230, 0xFFF97316, 0xFFDC2626, 0xFF9F1239, 0xFF7C3AED, 0xFFDB2777, //
  0xFF111827, 0xFF6B7280, 0xFFF8FAFC, 0xFF92400E,
];

class _EditorScreenState extends State<EditorScreen> {
  String format = 'T20I';
  String nation = 'India';

  GameData get data => widget.data;
  Profile get profile => data.profile;

  @override
  Widget build(BuildContext context) {
    final raw = data.rawSquads(format).byNation[nation] ?? const <Player>[];
    final kit = kitFor(nation);
    return Scaffold(
      appBar: AppBar(title: const Text('Team and player editor')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  key: const Key('editor_nation'),
                  isExpanded: true,
                  initialValue: nation,
                  decoration: const InputDecoration(labelText: 'Team', border: OutlineInputBorder()),
                  items: [
                    for (final n in nations)
                      DropdownMenuItem(
                        value: n,
                        child: Text(n, maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => setState(() => nation = v!),
                ),
              ),
              const SizedBox(width: 12),
              DropdownButton<String>(
                key: const Key('editor_format'),
                value: format,
                items: [
                  for (final f in const ['T20I', 'ODI', 'Test']) DropdownMenuItem(value: f, child: Text(f)),
                ],
                onChanged: (v) => setState(() => format = v!),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Text('Kit', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(width: 12),
              _Swatch(color: kit.shirt, big: true),
              const SizedBox(width: 6),
              _Swatch(color: kit.cap, big: true),
              const Spacer(),
              if (profile.kits.containsKey(nation))
                TextButton(
                  key: const Key('kit_reset'),
                  onPressed: () => _saveKit(null),
                  child: const Text('Original kit'),
                ),
            ],
          ),
          const SizedBox(height: 6),
          const Text('Shirt'),
          _palette('kit_shirt', kit.shirt, (c) => _saveKit((c, kit.cap.toARGB32()))),
          const SizedBox(height: 6),
          const Text('Cap and trim'),
          _palette('kit_trim', kit.cap, (c) => _saveKit((kit.shirt.toARGB32(), c))),
          const Divider(height: 28),
          Text(
            'Players (${formatNames[format]}). Tap one to change the name or ratings.',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          for (final p in raw)
            ListTile(
              key: Key('edit_${p.id}'),
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(profile.apply(p).name),
              subtitle: Text(_line(p)),
              trailing: profile.edits.containsKey(p.id) ? const Icon(Icons.edit, size: 18) : null,
              onTap: () => _edit(p),
            ),
        ],
      ),
    );
  }

  String _line(Player p) {
    final now = profile.apply(p);
    final e = profile.edits[p.id];
    final changed = e == null ? '' : ' · edited';
    return 'Bat ${now.batRating}${p.bowls ? ' · Bowl ${now.bowlRating}' : ''}$changed';
  }

  Widget _palette(String key, Color now, ValueChanged<int> pick) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final (i, c) in kitPalette.indexed)
        InkWell(
          key: Key('${key}_$i'),
          onTap: () => pick(c),
          child: _Swatch(color: Color(c), selected: now.toARGB32() == c),
        ),
    ],
  );

  Future<void> _saveKit((int, int)? k) async {
    setState(() {
      if (k == null) {
        profile.kits.remove(nation);
      } else {
        profile.kits[nation] = k;
      }
      data.syncKits();
    });
    await profile.save();
  }

  Future<void> _edit(Player p) async {
    final e = profile.edits[p.id] ?? const PlayerEdit();
    final name = TextEditingController(text: e.name ?? '');
    var bat = e.bat, bowl = e.bowl;
    final result = await showDialog<PlayerEdit?>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, set) => AlertDialog(
          title: Text(p.name),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const Key('edit_name'),
                controller: name,
                decoration: InputDecoration(labelText: 'Name in your game', hintText: p.name),
              ),
              const SizedBox(height: 12),
              Text('Batting ${_pct(bat)}'),
              Slider(
                key: const Key('edit_bat'),
                value: bat,
                min: 0.8,
                max: 1.2,
                divisions: 8,
                onChanged: (v) => set(() => bat = v),
              ),
              if (p.bowls) ...[
                Text('Bowling ${_pct(bowl)}'),
                Slider(
                  key: const Key('edit_bowl'),
                  value: bowl,
                  min: 0.8,
                  max: 1.2,
                  divisions: 8,
                  onChanged: (v) => set(() => bowl = v),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              key: const Key('edit_reset'),
              onPressed: () => Navigator.pop(context, const PlayerEdit()),
              child: const Text('Original'),
            ),
            FilledButton(
              key: const Key('edit_save'),
              onPressed: () => Navigator.pop(context, PlayerEdit(name: name.text.trim(), bat: bat, bowl: bowl)),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (result == null) return;
    setState(() {
      if (result.isEmpty) {
        profile.edits.remove(p.id);
      } else {
        profile.edits[p.id] = result;
      }
      data.refresh();
    });
    await profile.save();
  }

  static String _pct(double v) {
    final d = ((v - 1) * 100).round();
    return d == 0 ? '(as the data has it)' : '(${d > 0 ? '+' : ''}$d%)';
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.color, this.selected = false, this.big = false});
  final Color color;
  final bool selected, big;

  @override
  Widget build(BuildContext context) => Container(
    width: big ? 30 : 32,
    height: big ? 30 : 32,
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      border: Border.all(color: selected ? Colors.black : const Color(0x33000000), width: selected ? 3 : 1),
    ),
  );
}

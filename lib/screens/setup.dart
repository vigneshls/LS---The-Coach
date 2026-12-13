import 'package:cricket_engine/cricket_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../view/section.dart';

import '../game_data.dart';
import '../session.dart';
import 'squad.dart';

class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key, required this.data});
  final GameData data;

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  String format = 'T20I';
  String you = 'India';
  String opponent = 'Australia';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Quick match')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SectionHeader(
            'Format',
            hint: switch (format) {
              'ODI' => '50 overs a side',
              'Test' => 'Two innings each, up to 5 days',
              _ => '20 overs a side',
            },
            padding: const EdgeInsets.only(bottom: 8),
          ),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'T20I', label: Text('T20')),
              ButtonSegment(value: 'ODI', label: Text('ODI')),
              ButtonSegment(value: 'Test', label: Text('Test')),
            ],
            selected: {format},
            onSelectionChanged: (s) => setState(() => format = s.first),
          ),
          const SizedBox(height: 24),
          _nationPicker(
            'You coach',
            you,
            (v) => setState(() {
              you = v;
              if (opponent == v) opponent = nations.firstWhere((n) => n != v);
            }),
          ),
          const SizedBox(height: 16),
          _nationPicker('Against', opponent, (v) => setState(() => opponent = v), exclude: you),
          const SizedBox(height: 32),
          FilledButton(
            key: const Key('pick_team'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) =>
                    SquadScreen(session: GameSession(widget.data), format: format, you: you, opponent: opponent),
              ),
            ),
            child: const Text('Pick your XI'),
          ),
        ],
      ),
    );
  }

  Widget _nationPicker(String label, String value, ValueChanged<String> onChanged, {String? exclude}) {
    return DropdownButtonFormField<String>(
      key: ValueKey('$label|$value|$exclude'),
      initialValue: value,
      decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
      items: [
        for (final n in nations)
          if (n != exclude) DropdownMenuItem(value: n, child: Text(n)),
      ],
      onChanged: (v) => onChanged(v!),
    );
  }
}

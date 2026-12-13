import 'package:material_ui/material_ui.dart';

import '../sfx.dart';

/// All sound, then Bat, Ball, Players and Crowd, each with its own switch. Used in the match
/// screen's sound sheet and in Settings.
class SoundSwitches extends StatelessWidget {
  const SoundSwitches({super.key, this.dark = false});

  /// White text and gold switches on the match screen's dark sheet.
  final bool dark;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([Sfx.muted, ...Sfx.groupOn.values]),
    builder: (context, _) {
      final allOn = !Sfx.muted.value;
      final title = dark ? Colors.white : null, sub = dark ? Colors.white70 : null;
      final off = dark ? Colors.white38 : null;
      final gold = dark ? const Color(0xFFF2C230) : null;
      final track = dark ? const Color(0xFF223A66) : null, thumb = dark ? Colors.white70 : null;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SwitchListTile(
            key: const Key('sound_all'),
            title: Text(
              'All sound',
              style: TextStyle(color: title, fontWeight: FontWeight.w800),
            ),
            value: allOn,
            activeThumbColor: gold,
            inactiveTrackColor: track,
            inactiveThumbColor: thumb,
            onChanged: (v) => Sfx.setMuted(!v),
          ),
          for (final g in SoundGroup.values)
            SwitchListTile(
              key: Key('sound_${g.name}'),
              title: Text(
                soundGroupNames[g]!,
                style: TextStyle(color: allOn ? title : off, fontWeight: FontWeight.w700),
              ),
              subtitle: Text(soundGroupHints[g]!, style: TextStyle(color: allOn ? sub : off)),
              value: Sfx.groupOn[g]!.value,
              activeThumbColor: gold,
              inactiveTrackColor: track,
              inactiveThumbColor: thumb,
              onChanged: allOn ? (v) => Sfx.setGroup(g, v) : null,
            ),
        ],
      );
    },
  );
}

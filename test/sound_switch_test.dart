import 'package:cricket_coach/sfx.dart';
import 'package:cricket_coach/view/sound_panel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('every cue belongs to one group, and a group switch silences only its cues', () async {
    await Sfx.loadMuted();
    expect(Cue.values.every((c) => Sfx.allows(c)), isTrue);
    Sfx.setGroup(SoundGroup.crowd, false);
    expect(Sfx.allows(Cue.cheer), isFalse);
    expect(Sfx.allows(Cue.bigCheer), isFalse);
    expect(Sfx.allows(Cue.bat), isTrue);
    Sfx.setGroup(SoundGroup.crowd, true);
    Sfx.setMuted(true);
    expect(Cue.values.any((c) => Sfx.allows(c)), isFalse);
    Sfx.setMuted(false);
    // kept between runs
    Sfx.setGroup(SoundGroup.ball, false);
    await Future<void>.delayed(Duration.zero);
    Sfx.groupOn[SoundGroup.ball]!.value = true;
    await Sfx.loadMuted();
    expect(Sfx.groupOn[SoundGroup.ball]!.value, isFalse);
    Sfx.setGroup(SoundGroup.ball, true);
  });

  testWidgets('switches flip the groups', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SoundSwitches())));
    await tester.tap(find.byKey(const Key('sound_bat')));
    await tester.pump();
    expect(Sfx.groupOn[SoundGroup.bat]!.value, isFalse);
    await tester.tap(find.byKey(const Key('sound_bat')));
    await tester.pump();
    expect(Sfx.groupOn[SoundGroup.bat]!.value, isTrue);
  });
}

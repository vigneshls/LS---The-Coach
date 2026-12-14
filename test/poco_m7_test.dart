import 'dart:convert';
import 'dart:io';

import 'package:cricket_coach/game_data.dart';
import 'package:cricket_coach/game_speed.dart';
import 'package:cricket_coach/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_flow_test.dart' show answerReviews;

Map<String, dynamic> _read(String name) =>
    jsonDecode(File('packages/cricket_engine/assets/$name').readAsStringSync()) as Map<String, dynamic>;

/// The Poco M7: 720 x 1640 pixels (6.88 inch), shown here at the two densities HyperOS offers
/// (360 and 393 dp wide), with the camera notch on top and the gesture bar below.
void main() {
  late GameData data;
  setUpAll(() => data = GameData(_read('player_pack.json'), _read('base_rates.json'), _read('calibration.json')));
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    GameSpeed.value.value = 1;
  });

  Future<void> poco(WidgetTester tester, double dpr) async {
    tester.view.physicalSize = const Size(720, 1640);
    tester.view.devicePixelRatio = dpr;
    tester.view.padding = const FakeViewPadding(top: 70, bottom: 40);
    tester.view.viewPadding = const FakeViewPadding(top: 70, bottom: 40);
    addTearDown(tester.view.reset);
  }

  String score(WidgetTester tester) => (tester.widget(find.byKey(const Key('score'))) as Text).data!;

  Future<void> toMatch(WidgetTester tester) async {
    await tester.pumpWidget(CoachApp(data: data));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('quick_match')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pick_team')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('start_match')));
    await tester.pumpAndSettle();
    await answerReviews(tester);
  }

  /// Plays an over and returns the score after [wait], and the score once the over has finished.
  Future<(String, String)> playOver(WidgetTester tester, Duration wait) async {
    await tester.tap(find.byKey(const Key('play_over')));
    await tester.pump();
    for (var t = Duration.zero; t < wait; t += const Duration(milliseconds: 100)) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final early = score(tester);
    await answerReviews(tester);
    return (early, score(tester));
  }

  for (final dpr in [2.0, 1.83]) {
    testWidgets('home, setup and match fit the Poco M7 at ${(720 / dpr).round()} dp', (tester) async {
      await poco(tester, dpr);
      await toMatch(tester);
      expect(find.byKey(const Key('speed_toggle')), findsOneWidget);
      await playOver(tester, const Duration(seconds: 1));
      await tester.tap(find.byKey(const Key('more')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('tab_scorecard')));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 300));
      await tester.pumpAndSettle();
    });
  }

  testWidgets('the speed button goes 1x, 2x, 4x and back, and is kept', (tester) async {
    await poco(tester, 2);
    await toMatch(tester);
    String label() => GameSpeed.label(GameSpeed.value.value);
    expect(label(), '1x');
    for (final want in ['2x', '4x', '1x', '2x']) {
      await tester.tap(find.byKey(const Key('speed_toggle')));
      await tester.pump();
      expect(find.text(want), findsOneWidget);
    }
    final p = await SharedPreferences.getInstance();
    expect(p.getInt('game_speed'), 2);
  });

  testWidgets('at 4x an over is shown in a quarter of the time', (tester) async {
    await poco(tester, 2);
    await toMatch(tester);
    // 1x: six balls take about 17 seconds, so after 5 seconds the over is still being shown
    var (early, last) = await playOver(tester, const Duration(seconds: 5));
    expect(early, isNot(last));
    GameSpeed.set(4);
    await tester.pump();
    (early, last) = await playOver(tester, const Duration(seconds: 5));
    expect(early, last);
  });
}

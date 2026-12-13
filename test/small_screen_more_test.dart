import 'dart:convert';
import 'dart:io';

import 'package:cricket_coach/game_data.dart';
import 'package:cricket_coach/screens/competition_setup.dart';
import 'package:cricket_coach/screens/editor.dart';
import 'package:cricket_coach/screens/field_editor.dart';
import 'package:cricket_coach/screens/franchise_screen.dart';
import 'package:cricket_coach/screens/home.dart';
import 'package:cricket_coach/screens/records.dart';
import 'package:cricket_coach/screens/saves.dart';
import 'package:cricket_coach/screens/scorecard.dart';
import 'package:cricket_coach/screens/setup.dart';
import 'package:cricket_coach/screens/spell_planner.dart';
import 'package:cricket_coach/session.dart';
import 'package:cricket_coach/view/depth.dart';
import 'package:cricket_engine/cricket_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _read(String name) =>
    jsonDecode(File('packages/cricket_engine/assets/$name').readAsStringSync()) as Map<String, dynamic>;

/// The older screens on a small phone (360 x 640) with a large font: nothing overflows.
void main() {
  late GameData data;
  setUp(() => SharedPreferences.setMockInitialValues({}));
  setUpAll(() => data = GameData(_read('player_pack.json'), _read('base_rates.json'), _read('calibration.json')));

  for (final scale in [1.0, 1.3]) {
    Future<void> show(WidgetTester tester, Widget home) async {
      tester.view.physicalSize = const Size(720, 1280);
      tester.view.devicePixelRatio = 2;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(MaterialApp(theme: appTheme(), home: home));
      await tester.pumpAndSettle();
      final scroll = find.byType(Scrollable);
      if (scroll.evaluate().isNotEmpty) {
        await tester.drag(scroll.first, const Offset(0, -2000));
        await tester.pumpAndSettle();
      }
    }

    testWidgets('home at text $scale', (t) => show(t, HomeScreen(data: data)));
    testWidgets('match setup at text $scale', (t) => show(t, SetupScreen(data: data)));
    testWidgets('competition setup at text $scale', (t) => show(t, CompetitionSetupScreen(data: data)));
    testWidgets('franchise at text $scale', (t) => show(t, FranchiseScreen(data: data)));
    testWidgets('records at text $scale', (t) => show(t, RecordsScreen(data: data)));
    testWidgets('saves at text $scale', (t) => show(t, LoadScreen(data: data)));
    testWidgets('editor at text $scale', (t) => show(t, EditorScreen(data: data)));
    for (final fmt in ['T20I', 'ODI', 'Test']) {
      GameSession play() {
        final s = GameSession(data);
        final xi = pickXi(s.squadFor(fmt, 'India'), formats[fmt]!.wicketCost);
        s.startMatch(fmt, 'India', xi, 'Australia', seed: 5);
        return s;
      }

      testWidgets('spell planner $fmt at text $scale', (t) => show(t, Scaffold(body: SpellPlanner(c: play().match!))));
      testWidgets('field editor $fmt at text $scale', (t) => show(t, Scaffold(body: FieldEditor(c: play().match!))));
    }
    testWidgets('scorecard at text $scale', (t) async {
      final s = GameSession(data);
      final xi = pickXi(s.squadFor('ODI', 'India'), formats['ODI']!.wicketCost);
      final c = s.startMatch('ODI', 'India', xi, 'Australia', seed: 4);
      while (!c.finished) {
        c.autoPlay();
      }
      await show(t, ScorecardScreen(match: c.match));
    });
  }
}

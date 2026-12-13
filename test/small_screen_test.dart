import 'dart:convert';
import 'dart:io';

import 'package:cricket_coach/game_data.dart';
import 'package:cricket_coach/screens/competition_screen.dart';
import 'package:cricket_coach/screens/match_screen.dart';
import 'package:cricket_coach/screens/name_squad.dart';
import 'package:cricket_coach/screens/settings.dart';
import 'package:cricket_coach/screens/squad.dart';
import 'package:cricket_coach/session.dart';
import 'package:cricket_coach/view/depth.dart';
import 'package:cricket_engine/cricket_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _read(String name) =>
    jsonDecode(File('packages/cricket_engine/assets/$name').readAsStringSync()) as Map<String, dynamic>;

/// The new screens and sheets on a small phone (360 x 640) and a large font: nothing overflows.
void main() {
  late GameData data;
  setUpAll(() => data = GameData(_read('player_pack.json'), _read('base_rates.json'), _read('calibration.json')));

  for (final scale in [1.0, 1.3]) {
    Future<void> small(WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(720, 1280);
      tester.view.devicePixelRatio = 2;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    }

    Widget app(Widget home) => MaterialApp(theme: appTheme(), home: home);

    GameSession cup() {
      final d = tournaments.firstWhere((t) => t.name.contains('T20'));
      return GameSession(data, comp: Competition.tournament(d, 'T20I', 'India', d.defaultTeams, 7));
    }

    Future<void> dismiss(WidgetTester tester) async {
      for (final k in ['tutorial_skip', 'plan_skip', 'review_no']) {
        final w = find.byKey(Key(k));
        if (w.evaluate().isNotEmpty) {
          await tester.tap(w.first);
          await tester.pumpAndSettle();
        }
      }
    }

    testWidgets('name squad, hub, pick XI and scouting at text $scale', (tester) async {
      await small(tester);
      await tester.pumpWidget(app(NameSquadScreen(session: cup())));
      await tester.pumpAndSettle();
      final s = cup();
      s.nameSquads(pickSquad(s.poolFor('T20I', 'India'), formats['T20I']!.wicketCost));
      for (var k = 0; k < 3; k++) {
        s.simulateYourMatch();
      }
      await tester.pumpWidget(app(CompetitionScreen(session: s)));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -1500));
      await tester.pumpAndSettle();
      final next = s.comp!.next!;
      final opp = next.a == 'India' ? next.b : next.a;
      await tester.pumpWidget(app(SquadScreen(session: s, format: 'T20I', you: 'India', opponent: opp)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('scout')));
      await tester.pumpAndSettle();
    });

    testWidgets('auto play and sound sheets, settings at text $scale', (tester) async {
      await small(tester);
      final s = GameSession(data);
      final xi = pickXi(s.squadFor('ODI', 'India'), formats['ODI']!.wicketCost);
      s.startMatch('ODI', 'India', xi, 'Australia', seed: 3).autoPlay(overs: 10);
      await tester.pumpWidget(app(MatchScreen(session: s)));
      await tester.pumpAndSettle();
      await dismiss(tester);
      await tester.tap(find.byKey(const Key('more')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('auto_play')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('auto_play_10')));
      await tester.pumpAndSettle();
      await dismiss(tester);
      expect(s.match!.inn.oversDone >= 20 || s.match!.inn.number > 1, isTrue);
      await tester.tap(find.byKey(const Key('sound_toggle')));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      await tester.pumpWidget(app(SettingsScreen(data: data)));
      await tester.pumpAndSettle();
    });
  }
}

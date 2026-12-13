import 'dart:convert';
import 'dart:io';

import 'package:cricket_coach/game_data.dart';
import 'package:cricket_coach/main.dart';
import 'package:cricket_coach/screens/match_screen.dart';
import 'package:cricket_coach/session.dart';
import 'package:cricket_coach/view/scene.dart';
import 'package:cricket_engine/cricket_engine.dart';
import 'package:flutter/gestures.dart' show kLongPressTimeout;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _read(String name) =>
    jsonDecode(File('packages/cricket_engine/assets/$name').readAsStringSync()) as Map<String, dynamic>;

void main() {
  late GameData data;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    data = GameData(_read('player_pack.json'), _read('base_rates.json'), _read('calibration.json'));
  });

  Future<void> big(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
  }

  /// A T20 where you win the toss, on the match screen.
  Future<GameSession> openMatch(WidgetTester tester, {bool tutorial = false, bool bowlFirst = false}) async {
    final s = GameSession(data);
    final xi = pickXi(s.squadFor('T20I', 'India'), formats['T20I']!.wicketCost);
    for (var seed = 1; seed < 200; seed++) {
      if (s.startMatch('T20I', 'India', xi, 'Australia', seed: seed).tossPending) break;
    }
    await tester.pumpWidget(
      MaterialApp(
        home: MatchScreen(session: s, tutorial: tutorial),
      ),
    );
    await tester.pumpAndSettle();
    if (bowlFirst) {
      await tester.tap(find.byKey(const Key('toss_bowl')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('plan_skip')));
      await tester.pumpAndSettle();
    }
    return s;
  }

  testWidgets('toss and pitch report: you choose to bat or bowl', (tester) async {
    await big(tester);
    final s = await openMatch(tester);
    expect(find.byKey(const Key('conditions')), findsOneWidget);
    expect(find.textContaining('Pitch:'), findsOneWidget);
    expect(find.byKey(const Key('toss_prompt')), findsOneWidget);
    await tester.tap(find.byKey(const Key('toss_bat')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('toss_prompt')), findsNothing);
    expect(s.match!.youBat, isTrue);
    expect(s.match!.tossLine, contains('bat first'));
  });

  testWidgets('bowling calls: your own field within the limits, and line and length', (tester) async {
    await big(tester);
    final s = await openMatch(tester, bowlFirst: true);
    final c = s.match!;
    expect(c.youBat, isFalse);
    await tester.tap(find.byKey(const Key('calls_chip')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('line_yorkers')));
    await tester.pumpAndSettle();
    expect(c.linePlan, BowlingPlan.yorkers);
    final calls = find.descendant(of: find.byKey(const Key('bowling_calls')), matching: find.byType(Scrollable));
    await tester.scrollUntilVisible(find.byKey(const Key('line_hint')), 100, scrollable: calls);
    expect(find.text(bowlingPlanHints[BowlingPlan.yorkers]!), findsOneWidget);
    await tester.scrollUntilVisible(find.byKey(const Key('field_custom')), -100, scrollable: calls);

    await tester.tap(find.byKey(const Key('field_custom')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('field_count')), findsOneWidget);
    // a third fielder out deep in the powerplay is refused
    await tester.tap(find.byKey(const Key('field_start_attacking')));
    await tester.pumpAndSettle();
    final start = presetSetup(FieldPreset.attacking, c.maxDeep).spots;
    final ring = {for (final f in fieldPositions) f.id: f.zone == Zone.ring};
    final room = start.where((id) => ring[id]!).take(3).toList();
    final extra = fieldPositions.where((f) => f.zone == Zone.deep && !start.contains(f.id)).take(3).toList();
    for (final id in room) {
      await tester.tap(find.byKey(Key('fp_$id')));
    }
    for (final f in extra) {
      await tester.tap(find.byKey(Key('fp_${f.id}')));
    }
    await tester.pumpAndSettle();
    final msg = (tester.widget(find.byKey(const Key('field_message'))) as Text).data!;
    expect(msg, contains('deep'));
    await tester.tap(find.byKey(const Key('field_start_attacking')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('field_use')));
    await tester.pumpAndSettle();
    expect(c.customField, isNotNull);
    expect(c.shownSpots.length, 9);

    await tester.tap(find.byKey(const Key('calls_done')));
    await tester.pumpAndSettle();
    expect(find.textContaining('CUSTOM'), findsWidgets);
    await tester.tap(find.byKey(const Key('play_over')));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(c.inn.oversDone, 1);
    expect(c.inn.events.where((e) => e.plan == BowlingPlan.yorkers.index), isNotEmpty);
  });

  testWidgets('batter calls, change of order, commentary and charts', (tester) async {
    await big(tester);
    final s = await openMatch(tester);
    final c = s.match!;
    await tester.tap(find.byKey(const Key('toss_bat')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('calls_chip')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('batter_calls')));
    await tester.pumpAndSettle();
    final striker = c.inn.strikerPlayer;
    await tester.tap(find.descendant(of: find.byKey(Key('intent_${striker.id}')), matching: find.text('Go hard')));
    await tester.pumpAndSettle();
    expect(c.intents[striker.id], 1);
    final last = c.yetToBat.last;
    await tester.scrollUntilVisible(find.byKey(Key('next_${last.id}')), 200);
    await tester.tap(find.descendant(of: find.byKey(Key('next_${last.id}')), matching: find.text('SEND IN NEXT')));
    await tester.pumpAndSettle();
    expect(c.yetToBat.first.id, last.id);
    Navigator.of(tester.element(find.byKey(const Key('batter_calls')))).pop();
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.byKey(const Key('batter_calls')))).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('play_over')));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    await tester.tap(find.byKey(const Key('more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tab_commentary')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('commentary_feed')), findsOneWidget);
    expect(find.text('0.1'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tab_stats')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('wagon_wheel')), findsOneWidget);
    expect(find.byKey(const Key('pitch_map')), findsOneWidget);
  });

  testWidgets('guided match: step through, and it is remembered as done', (tester) async {
    await big(tester);
    await openMatch(tester, tutorial: true);
    expect(find.byKey(const Key('tutorial')), findsOneWidget);
    for (var i = 0; i < tutorialSteps.length; i++) {
      expect((tester.widget(find.byKey(const Key('tutorial_text'))) as Text).data, tutorialSteps[i]);
      await tester.tap(find.byKey(const Key('tutorial_next')));
      await tester.pumpAndSettle();
    }
    expect(find.byKey(const Key('tutorial')), findsNothing);
    expect(data.profile.tutorialDone, isTrue);
  });

  testWidgets('squad: pick a captain, it is kept for next time and used in the match', (tester) async {
    await big(tester);
    await tester.pumpWidget(CoachApp(data: data));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('quick_match')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pick_team')));
    await tester.pumpAndSettle();
    final xi = pickXi(data.squads('T20I').byNation['India']!, formats['T20I']!.wicketCost);
    final pick = xi[3];
    await tester.tap(find.byKey(Key('captain_${pick.id}')));
    await tester.pumpAndSettle();
    expect(data.profile.captainOf('India'), pick.id);
    expect(find.textContaining('Captain'), findsWidgets);
    await tester.tap(find.byKey(const Key('start_match')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('score')), findsOneWidget);
  });

  testWidgets('squad: hold and drag a row to reorder, drag or tap to swap a bench player in', (tester) async {
    await big(tester);
    await tester.pumpWidget(CoachApp(data: data));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('quick_match')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pick_team')));
    await tester.pumpAndSettle();
    final squad = data.squads('T20I').byNation['India']!;
    final xi = pickXi(squad, formats['T20I']!.wicketCost);
    final bench = squad.where((p) => !xi.contains(p)).toList();
    String nameAt(int place) =>
        (tester.widget<Text>(find.descendant(of: find.byType(ListTile).at(place), matching: find.byType(Text)).at(1)))
            .data!;

    // hold the opener's row (not the number) and drag it down
    final first = find.byKey(Key('xi_${xi[0].id}'));
    final rowHeight = tester.getSize(first).height;
    final g = await tester.startGesture(tester.getCenter(first) + const Offset(40, 0));
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    for (var k = 0; k < 10; k++) {
      await g.moveBy(Offset(0, rowHeight * 2.2 / 10));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await tester.pumpAndSettle();
    // rows differ in height, so check the move, not the exact place
    expect([for (var k = 1; k < 8; k++) nameAt(k)], contains(xi[0].name));
    expect(nameAt(0), xi[1].name);

    // hold a bench player and drop them on the number 11, just above the bench
    final incoming = bench.first;
    final target = find.byKey(Key('xi_${xi[10].id}'));
    // a tall screen, so the XI and the bench both show without scrolling
    tester.view.physicalSize = const Size(1080, 9000);
    await tester.pumpAndSettle();
    final from = tester.getCenter(find.byKey(Key('bench_${incoming.id}')));
    final to = tester.getCenter(target);
    final drag = await tester.startGesture(from);
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    for (var k = 0; k < 20; k++) {
      await drag.moveBy((to - from) / 20);
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.textContaining('Drop to replace with ${incoming.name}'), findsOneWidget);
    await drag.up();
    await tester.pumpAndSettle();
    expect(find.byKey(Key('xi_${incoming.id}')), findsOneWidget);
    expect(find.byKey(Key('xi_${xi[10].id}')), findsNothing);

    // tap fallback: the swap button brings a bench player in for the one you pick
    final second = bench[1];
    await tester.tap(find.byKey(Key('swap_in_${second.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('swap_out_${xi[5].id}')));
    await tester.pumpAndSettle();
    expect(find.byKey(Key('xi_${second.id}')), findsOneWidget);
    expect(find.byKey(Key('xi_${xi[5].id}')), findsNothing);
  });

  testWidgets('home: settings, records, editor', (tester) async {
    await big(tester);
    await tester.pumpWidget(CoachApp(data: data));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('difficulty_hard')));
    await tester.pumpAndSettle();
    expect(data.profile.difficulty, Difficulty.hard);
    expect(find.text(difficultyHints[Difficulty.hard]!), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('records')));
    await tester.pumpAndSettle();
    expect(find.textContaining('No T20 matches yet'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('editor')));
    await tester.pumpAndSettle();
    final p = data.rawSquads('T20I').byNation['India']!.first;
    await tester.tap(find.byKey(Key('edit_${p.id}')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('edit_name')), 'Test Captain');
    await tester.drag(find.byKey(const Key('edit_bat')), const Offset(300, 0));
    await tester.tap(find.byKey(const Key('edit_save')));
    await tester.pumpAndSettle();
    final now = data.squads('T20I').byNation['India']!.firstWhere((x) => x.id == p.id);
    expect(now.name, 'Test Captain');
    expect(now.batRating, greaterThan(p.batRating));
    await tester.tap(find.byKey(const Key('kit_shirt_8')));
    await tester.pumpAndSettle();
    expect(kitFor('India').shirt.toARGB32(), 0xFFDC2626);
  });

  testWidgets('franchise: pick a side, bid, let the computer finish, start the league', (tester) async {
    await big(tester);
    await tester.pumpWidget(CoachApp(data: data));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('franchise')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('franchise_HHK')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('auction_player')), findsOneWidget);
    await tester.tap(find.byKey(const Key('auction_bid')));
    await tester.pumpAndSettle();
    expect((tester.widget(find.byKey(const Key('auction_status'))) as Text).data, isNot('No bid yet'));
    await tester.tap(find.byKey(const Key('auction_settle')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('auction_auto')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('league_start')));
    await tester.pumpAndSettle();
    expect(find.text('Franchise League'), findsOneWidget);
    expect(find.byKey(const Key('comp_status')), findsOneWidget);
  });

  test('a quick match you finish goes into the career records', () {
    final s = GameSession(data);
    final xi = pickXi(s.squadFor('T20I', 'India'), formats['T20I']!.wicketCost);
    final c = s.startMatch('T20I', 'India', xi, 'Australia', seed: 3);
    while (!c.finished) {
      if (c.reviewDecision != null) {
        c.decideReview(false);
      } else {
        c.simulateInnings();
      }
    }
    s.recordMatch();
    expect(data.profile.career.matchesPlayed, 1);
    expect(data.profile.career.format('T20I').values.any((r) => r.runs > 0), isTrue);
  });

  test('franchise season: coach a fixture with the auction squad, play out, players develop', () {
    final s = GameSession(data, franchise: FranchiseSeason.start(data.allPlayers('T20I'), 'Hill Tigers', 11));
    s.franchise!.auction.autoFinish();
    s.comp = s.franchise!.startLeague();
    final k = s.comp!;
    k.simulateToYourMatch(s.makeMatch);
    final f = k.next!;
    s.fixtureId = f.id;
    final squad = s.squadFor('T20I', 'Hill Tigers');
    expect(squad.length, inInclusiveRange(12, 16));
    final c = s.startMatch('T20I', 'Hill Tigers', pickXi(squad, formats['T20I']!.wicketCost), f.a == k.you ? f.b : f.a);
    while (!c.finished) {
      if (c.reviewDecision != null) {
        c.decideReview(false);
      } else {
        c.simulateInnings();
      }
    }
    s.recordMatch();
    expect(k.fixtures[f.id].result, isNotNull);
    while (k.next != null) {
      final n = k.next!;
      k.record(n, FixtureResult.of(s.makeMatch('T20I', n.a, n.b, n.seed).playAll()));
    }
    s.endSeasonIfDone();
    expect(k.finished, isTrue);
    expect(s.seasonNews.first, contains('Season 1 is over'));
    expect(data.profile.development.season, 2);
    final j = jsonDecode(jsonEncode(s.toJson())) as Map<String, dynamic>;
    final back = GameSession.fromJson(j, data);
    expect(identical(back.franchise!.league, back.comp), isTrue);
  });
}

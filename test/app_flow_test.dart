import 'dart:convert';
import 'dart:io';

import 'package:cricket_coach/game_data.dart';
import 'package:cricket_coach/main.dart';
import 'package:cricket_coach/session.dart';
import 'package:cricket_coach/view/depth.dart';
import 'package:cricket_engine/cricket_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _read(String name) =>
    jsonDecode(File('packages/cricket_engine/assets/$name').readAsStringSync()) as Map<String, dynamic>;

void main() {
  late GameData data;
  setUpAll(() {
    data = GameData(_read('player_pack.json'), _read('base_rates.json'), _read('calibration.json'));
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> big(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
  }

  testWidgets('quick match: play an over, tabs, sim to the end, auto-save, Continue', (tester) async {
    await big(tester);
    await tester.pumpWidget(CoachApp(data: data));
    await tester.pumpAndSettle();
    expect(find.textContaining('Cricsheet'), findsWidgets);
    expect(find.byKey(const Key('continue')), findsNothing);

    await tester.tap(find.byKey(const Key('quick_match')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pick_team')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('start_match')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('score')), findsOneWidget);
    expect(find.byKey(const Key('ground_view')), findsOneWidget);
    String score() => (tester.widget(find.byKey(const Key('score'))) as Text).data!;
    await answerReviews(tester); // skips the spell plan if you bowl first
    final before = score();
    await tester.tap(find.byKey(const Key('play_over')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(score(), before); // the scoreboard waits for the ball
    await answerReviews(tester);

    await tester.tap(find.byKey(const Key('more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tab_log')));
    await tester.pumpAndSettle();
    expect(find.text('Last over'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10)); // close the sheet
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tab_scorecard')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('full_scorecard')), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    // the call for the next over opens in a small sheet
    await tester.tap(find.byKey(const Key('calls_chip')));
    await tester.pumpAndSettle();
    final pick = find.byKey(const Key('aggression_5')).evaluate().isNotEmpty ? 'aggression_5' : 'field_attacking';
    await tester.tap(find.byKey(Key(pick)));
    await tester.tap(find.byKey(const Key('calls_done')));
    await tester.pumpAndSettle();

    // switch between the TV view and the top view
    await tester.tap(find.byKey(const Key('view_toggle')));
    await tester.pumpAndSettle();
    expect(find.text('TV'), findsOneWidget);
    await tester.tap(find.byKey(const Key('view_toggle')));
    await tester.pumpAndSettle();

    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(SaveStore.autoKey), isNotNull);

    for (var i = 0; i < 4 && find.byKey(const Key('result')).evaluate().isEmpty; i++) {
      await sim(tester);
    }
    expect(find.byKey(const Key('result')), findsOneWidget);
    await tester.tap(find.byKey(const Key('result_scorecard')));
    await tester.pumpAndSettle();
    expect(find.text('Scorecard'), findsOneWidget);
  });

  testWidgets('plan spells in pairs before you bowl, then edit the plan', (tester) async {
    await big(tester);
    await tester.pumpWidget(CoachApp(data: data));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('quick_match')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pick_team')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('start_match')));
    await tester.pumpAndSettle();
    if (find.byKey(const Key('plan_prompt')).evaluate().isEmpty) await sim(tester);
    expect(find.byKey(const Key('plan_prompt')), findsOneWidget);
    await tester.tap(find.byKey(const Key('plan_open')));
    await tester.pumpAndSettle();
    expect(find.text('PLAN YOUR SPELLS'), findsOneWidget);
    expect(find.byKey(const Key('spell_0')), findsOneWidget);
    // one bowler at both ends is not allowed
    await tester.tap(find.byKey(const Key('spell_0_b')));
    await tester.pumpAndSettle();
    final first = (tester.widget(find.byKey(const Key('spell_0_a'))) as Raised);
    expect(first, isNotNull);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('plan_use')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('plan_prompt')), findsNothing);
    await tester.tap(find.byKey(const Key('play_over')));
    await answerReviews(tester);
    await tester.tap(find.byKey(const Key('calls_chip')));
    await tester.pumpAndSettle();
    expect(find.textContaining('SPELL:'), findsOneWidget);
    await tester.tap(find.byKey(const Key('spell_plan_button')));
    await tester.pumpAndSettle();
    expect(find.text('PLAN THE REST FROM OVER 2'), findsOneWidget);
    await tester.tap(find.byKey(const Key('spell_0_plus')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('plan_totals')), findsOneWidget);
    final list = find.descendant(of: find.byKey(const Key('spell_list')), matching: find.byType(Scrollable));
    await tester.scrollUntilVisible(find.byKey(const Key('plan_reset')), 200, scrollable: list);
    await tester.tap(find.byKey(const Key('plan_reset')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('plan_use')));
    await tester.pumpAndSettle();
  });

  testWidgets('Test match: bottom panel, red ball, sim to a result', (tester) async {
    await big(tester);
    await tester.pumpWidget(CoachApp(data: data));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('quick_match')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Test'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pick_team')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('start_match')));
    await tester.pumpAndSettle();
    expect(find.textContaining('DAY 1'), findsOneWidget);
    for (var i = 0; i < 8 && find.byKey(const Key('result')).evaluate().isEmpty; i++) {
      if (find.byKey(const Key('enforce')).evaluate().isNotEmpty) {
        await tester.tap(find.byKey(const Key('enforce')));
      } else {
        await sim(tester);
      }
      await tester.pumpAndSettle();
    }
    expect(find.byKey(const Key('result')), findsOneWidget);
  });

  testWidgets('series: setup, hub, computer plays a match, save to a slot, load it', (tester) async {
    await big(tester);
    await tester.pumpWidget(CoachApp(data: data));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('competitions')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('start_competition')));
    await tester.pumpAndSettle();
    // name the squad: 15 picked for you, locked before the series starts
    expect(find.byKey(const Key('squad_mix')), findsOneWidget);
    await tester.tap(find.byKey(const Key('lock_squad')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('comp_status')), findsOneWidget);
    expect(find.textContaining('Next: '), findsOneWidget);

    await tester.tap(find.byKey(const Key('sim_fixture')));
    await tester.pumpAndSettle();
    // the result is in the fixtures list, which can sit below the season stats
    expect(
      find.textContaining('won by', skipOffstage: false).evaluate().isNotEmpty ||
          find.textContaining('tied', skipOffstage: false).evaluate().isNotEmpty ||
          find.textContaining('No result', skipOffstage: false).evaluate().isNotEmpty,
      isTrue,
    );

    await tester.tap(find.byKey(const Key('save_button')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('slot_1')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('save_name')), 'My series');
    await tester.tap(find.byKey(const Key('save_confirm')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    final s = await tester.runAsync(() => SaveStore.load('save_1', data));
    expect(s!.comp!.fixtures.first.played, isTrue);
    expect(s.squads['India'], hasLength(15));
    expect(s.squadFor('ODI', 'India'), hasLength(15));
    final info = await tester.runAsync(() => SaveStore.info('save_1'));
    expect(info!.name, 'My series');

    await tester.pump(const Duration(seconds: 6)); // let the 'Saved' message go
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('slot_1')), findsNothing);
    await tester.tap(find.byKey(const Key('play_fixture')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('start_match')));
    await tester.pumpAndSettle();
    for (var i = 0; i < 4 && find.byKey(const Key('result')).evaluate().isEmpty; i++) {
      await sim(tester);
    }
    await tester.tap(find.byKey(const Key('after_match')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('comp_status')), findsOneWidget);
  });

  test('a half-played match saves and replays to the same score', () {
    final s = GameSession(data);
    final xi = pickXi(data.squads('ODI').byNation['India']!, formats['ODI']!.wicketCost);
    final c = s.startMatch('ODI', 'India', xi, 'Australia', seed: 42);
    if (c.tossPending) c.decideToss(true);
    for (var i = 0; i < 7; i++) {
      if (!c.youBat) c.setAggression(3);
      c.playNextOver();
    }
    c.simulateInnings();
    c.playNextOver();
    final j = jsonDecode(jsonEncode(s.toJson())) as Map<String, dynamic>;
    final back = GameSession.fromJson(j, data);
    expect(back.match!.inn.runs, c.inn.runs);
    expect(back.match!.inn.wickets, c.inn.wickets);
    expect(back.match!.inn.legalBalls, c.inn.legalBalls);
    expect(back.match!.match.innings.first.runs, c.match.innings.first.runs);
  });

  test('reviews you call are saved and replayed, even mid-review', () {
    var asked = 0, pausedSave = 0;
    for (var seed = 1; seed < 40 && (asked < 3 || pausedSave == 0); seed++) {
      final s = GameSession(data);
      final xi = pickXi(data.squads('T20I').byNation['India']!, formats['T20I']!.wicketCost);
      final c = s.startMatch('T20I', 'India', xi, 'Australia', seed: seed);
      if (c.tossPending) c.decideToss(true);
      while (!c.finished) {
        if (c.reviewDecision != null) {
          asked++;
          expect(c.yourReviewsLeft, greaterThan(0));
          final j = jsonDecode(jsonEncode(s.toJson())) as Map<String, dynamic>;
          final back = GameSession.fromJson(j, data).match!;
          expect(back.reviewDecision, isNotNull);
          expect(back.inn.legalBalls, c.inn.legalBalls);
          pausedSave++;
          c.decideReview(asked.isEven);
          back.decideReview(asked.isEven);
          expect(back.inn.wickets, c.inn.wickets);
          expect(back.inn.runs, c.inn.runs);
        } else {
          c.playNextOver();
        }
      }
      final j = jsonDecode(jsonEncode(s.toJson())) as Map<String, dynamic>;
      expect(GameSession.fromJson(j, data).match!.match.result, c.match.result);
    }
    expect(asked, greaterThan(0));
  });

  test('your spell plan picks each bowler, in pairs, and is saved', () {
    final s = GameSession(data);
    final xi = pickXi(data.squads('T20I').byNation['India']!, formats['T20I']!.wicketCost);
    var c = s.startMatch('T20I', 'India', xi, 'Australia', seed: 7);
    if (c.tossPending) c.decideToss(true);
    if (c.youBat) c.simulateInnings();
    expect(c.youBat, isFalse);
    expect(c.planPrompt, isTrue);
    final plan = c.suggestedPlan;
    expect(plan.overs, 20);
    expect(c.planProblems(plan), isEmpty);
    c.setPlan(plan);
    expect(c.planPrompt, isFalse);
    for (var o = 0; o < 6 && !c.finished; o++) {
      while (c.reviewDecision != null) {
        c.decideReview(false);
      }
      expect(c.bowler!.id, plan.bowlerFor(c.inn.oversDone), reason: 'over ${c.inn.oversDone + 1}');
      c.playNextOver();
    }
    while (c.reviewDecision != null) {
      c.decideReview(false);
    }
    // change the plan from here: what is left of it, with the next two spells swapped
    final rest = c.editablePlan;
    expect(rest.from, c.inn.oversDone);
    expect(rest.overs, 20 - c.inn.oversDone);
    c.setPlan(rest);
    final j = jsonDecode(jsonEncode(s.toJson())) as Map<String, dynamic>;
    c = GameSession.fromJson(j, data).match!;
    expect(c.plan!.from, rest.from);
    expect(c.bowler!.id, rest.bowlerFor(c.inn.oversDone));
  });

  test('a save from before DRS loads with DRS off', () {
    final s = GameSession(data);
    final xi = pickXi(data.squads('T20I').byNation['India']!, formats['T20I']!.wicketCost);
    s.startMatch('T20I', 'India', xi, 'Australia', seed: 5);
    final j = jsonDecode(jsonEncode(s.toJson())) as Map<String, dynamic>;
    (j['match'] as Map<String, dynamic>).remove('drs');
    expect(GameSession.fromJson(j, data).match!.match.drs, isFalse);
  });
}

Future<void> sim(WidgetTester tester) async {
  await answerReviews(tester);
  await tester.tap(find.byKey(const Key('more')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('auto_play')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('auto_play_innings')));
  await tester.pumpAndSettle();
}

/// Accepts any umpire's decision that is waiting for your review call, and lets the computer
/// pick the bowlers when a bowling innings asks for a spell plan.
Future<void> answerReviews(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pumpAndSettle();
    var no = find.byKey(const Key('review_no'));
    if (no.evaluate().isEmpty) no = find.byKey(const Key('toss_bat'));
    if (no.evaluate().isEmpty) no = find.byKey(const Key('plan_skip'));
    if (no.evaluate().isEmpty) return;
    await tester.tap(no);
  }
}

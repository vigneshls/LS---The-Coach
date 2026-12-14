import 'dart:convert';
import 'dart:io';

import 'package:cricket_coach/game_data.dart';
import 'package:cricket_coach/profile.dart';
import 'package:cricket_coach/screens/squad.dart';
import 'package:cricket_coach/session.dart';
import 'package:cricket_coach/view/depth.dart';
import 'package:cricket_engine/cricket_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _read(String name) =>
    jsonDecode(File('packages/cricket_engine/assets/$name').readAsStringSync()) as Map<String, dynamic>;

/// The pick screen opens with your Playing XI from the last match, in the same batting order.
void main() {
  late GameData data;
  setUp(() => SharedPreferences.setMockInitialValues({}));
  setUpAll(() => data = GameData(_read('player_pack.json'), _read('base_rates.json'), _read('calibration.json')));

  GameSession series() {
    data.profile.lastXi.clear();
    final s = GameSession(data, comp: Competition.series('ODI', 'India', 'Australia', 3, 11));
    s.nameSquads(pickSquad(s.poolFor('ODI', 'India'), formats['ODI']!.wicketCost));
    return s;
  }

  /// Your own XI: the best one with a bench player in for the No. 6 and the openers swapped.
  List<Player> mine(GameSession s) {
    final best = s.startingXi('ODI', 'India');
    // a bowler off the bench keeps at least five bowlers whoever goes out
    final bench = s.squadFor('ODI', 'India').firstWhere((p) => !best.contains(p) && p.bowls);
    return [best[1], best[0], ...best.sublist(2, 5), bench, ...best.sublist(6)];
  }

  test('next match opens with the last XI, same order', () {
    final s = series();
    final xi = mine(s);
    s.startMatch('ODI', 'India', xi, 'Australia');
    expect(s.startingXi('ODI', 'India').map((p) => p.id), xi.map((p) => p.id));
  });

  test('an injured player is swapped for a fit one in the same place', () {
    final s = series();
    final xi = mine(s);
    s.startMatch('ODI', 'India', xi, 'Australia');
    s.fitness.out[xi[3].id] = 1;
    final next = s.startingXi('ODI', 'India');
    expect(next.length, 11);
    expect(next.contains(xi[3]), isFalse);
    expect(next[3].bowls, xi[3].bowls);
    for (final i in [0, 1, 2, 4, 5, 6, 7, 8, 9, 10]) {
      expect(next[i].id, xi[i].id);
    }
    expect(validateXi(next, s.squadFor('ODI', 'India')), isNull);
  });

  test('the last XI is kept in the profile between runs', () {
    final s = series();
    final xi = mine(s);
    s.startMatch('ODI', 'India', xi, 'Australia');
    final back = Profile.fromJson(jsonDecode(jsonEncode(data.profile.toJson())) as Map<String, dynamic>);
    expect(back.lastXi[Profile.xiKey('ODI', 'India')], xi.map((p) => p.id).toList());
  });

  testWidgets('the pick screen shows the last XI', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final s = series();
    final xi = mine(s);
    s.startMatch('ODI', 'India', xi, 'Australia');
    s.match = null;
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: SquadScreen(session: s, format: 'ODI', you: 'India', opponent: 'Australia'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(xi[5].name), findsOneWidget);
    expect(tester.getTopLeft(find.text(xi[0].name)).dy < tester.getTopLeft(find.text(xi[1].name)).dy, isTrue);
  });
}

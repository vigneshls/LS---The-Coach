import 'dart:convert';
import 'dart:io';

import 'package:cricket_coach/game_data.dart';
import 'package:cricket_coach/session.dart';
import 'package:cricket_engine/cricket_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _read(String name) =>
    jsonDecode(File('packages/cricket_engine/assets/$name').readAsStringSync()) as Map<String, dynamic>;

void main() {
  late GameData data;
  setUpAll(() => data = GameData(_read('player_pack.json'), _read('base_rates.json'), _read('calibration.json')));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('auto play choices by format, and it stops after the chosen overs', () {
    const want = {
      'T20I': [5, 10, 15],
      'ODI': [10, 20, 30, 40],
      'Test': [25, 50, 100],
    };
    for (final f in want.keys) {
      final s = GameSession(data);
      final xi = pickXi(s.squadFor(f, 'India'), formats[f]!.wicketCost);
      final c = s.startMatch(f, 'India', xi, 'Australia', seed: 3);
      expect(c.autoPlayChoices, want[f], reason: f);
      final n = want[f]!.first;
      final start = c.inn.number;
      c.autoPlay(overs: n);
      // the same innings unless it ended early (all out)
      if (c.inn.number == start && !c.finished) expect(c.inn.oversDone, n, reason: f);
      c.autoPlay();
      expect(c.inn.number > start || c.finished, isTrue, reason: f);
    }
  });
}

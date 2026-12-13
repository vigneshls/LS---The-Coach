import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cricket_coach/game_data.dart';
import 'package:cricket_coach/match_controller.dart';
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

  for (final f in ['T20I', 'ODI', 'Test']) {
    test('fuzz $f', () {
      final problems = <String>[];
      for (var seed = 1; seed <= (f == 'Test' ? 12 : 30); seed++) {
        final r = Random(seed);
        final s = GameSession(data);
        final xi = pickXi(s.squadFor(f, 'India'), formats[f]!.wicketCost);
        final c = s.startMatch(f, 'India', xi, 'England', seed: seed);
        var guard = 0;
        while (!c.finished && guard++ < 3000) {
          if (c.tossPending) {
            c.decideToss(r.nextBool());
            continue;
          }
          if ((c.followOnDecision || c.reviewDecision != null) && r.nextInt(4) == 0) {
            final before = c.actions.length;
            c.autoPlay(overs: c.autoPlayChoices.first);
            if (c.actions.length == before) problems.add('$f $seed auto play stuck on a waiting decision');
            continue;
          }
          if (c.followOnDecision) {
            c.decideFollowOn(r.nextBool());
            continue;
          }
          if (c.reviewDecision != null) {
            c.decideReview(r.nextBool());
            continue;
          }
          final roll = r.nextInt(100);
          if (roll < 3) {
            final ch = c.autoPlayChoices;
            final before = (c.inn.number, c.inn.oversDone);
            c.autoPlay(overs: ch[r.nextInt(ch.length)]);
            if ((c.inn.number, c.inn.oversDone) == before && !c.finished && c.reviewDecision == null) {
              problems.add('$f $seed auto play did nothing at ${c.inn.number}/${c.inn.oversDone}');
            }
          } else if (roll < 5 && c.canDeclare) {
            c.declare();
          } else if (roll < 8) {
            // save and load mid-match: the replay must give the same score
            final j = jsonDecode(jsonEncode(c.toJson())) as Map<String, dynamic>;
            final d = MatchController.fromJson(j, null, data.model(f));
            final a = c.match.innings.map((i) => '${i.runs}/${i.wickets}/${i.legalBalls}').join(' ');
            final b = d.match.innings.map((i) => '${i.runs}/${i.wickets}/${i.legalBalls}').join(' ');
            if (a != b) problems.add('$f $seed replay differs: $a vs $b');
          } else {
            if (c.youBat) {
              c.setAggression(1 + r.nextInt(5));
            }
            final err = c.playNextOver();
            if (err != null) problems.add('$f $seed playNextOver: $err');
          }
        }
        if (!c.finished) problems.add('$f $seed did not finish');
        final res = c.match.result;
        if (res.isEmpty) problems.add('$f $seed no result line');
      }
      expect(problems.take(15).toList(), isEmpty);
    });
  }
}

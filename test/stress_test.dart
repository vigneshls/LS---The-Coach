import 'dart:convert';
import 'dart:io';

import 'package:cricket_coach/game_data.dart';
import 'package:cricket_coach/match_controller.dart';
import 'package:cricket_coach/session.dart';
import 'package:cricket_engine/cricket_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _read(String name) =>
    jsonDecode(File('packages/cricket_engine/assets/$name').readAsStringSync()) as Map<String, dynamic>;

/// Plays your match to the end the way a coach who lets the computer run it would.
void playOut(MatchController c) {
  for (var guard = 0; guard < 20000 && !c.finished; guard++) {
    if (c.tossPending) {
      c.decideToss(guard.isEven);
    } else if (c.reviewDecision != null) {
      c.decideReview(guard % 3 == 0);
    } else if (c.followOnDecision) {
      c.decideFollowOn(true);
    } else {
      c.simulateInnings();
    }
  }
  expect(c.finished, isTrue, reason: 'match did not finish');
}

String runs0(Competition c) {
  final (r, w) = c.leaders(1);
  return '${r.first.name} ${r.first.runs} / ${w.first.name} ${w.first.wickets}';
}

void main() {
  late GameData data;
  setUpAll(() {
    data = GameData(_read('player_pack.json'), _read('base_rates.json'), _read('calibration.json'));
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final d in tournaments) {
    for (final f in d.formatOptions) {
      test('${d.name} $f: whole tournament with locked squads, coached and computer matches', () {
        final you = d.defaultTeams[1];
        final comp = Competition.tournament(d, f, you, d.defaultTeams, d.name.length * 31 + f.length);
        final s = GameSession(data, comp: comp);
        s.nameSquads(pickSquad(s.poolFor(f, you), formats[f]!.wicketCost));
        var coached = 0;
        for (var guard = 0; guard < 200 && !comp.finished; guard++) {
          final next = s.playToYourMatch();
          if (next == null) break;
          s.fixtureId = next.id;
          if (coached < 2) {
            final opp = next.a == you ? next.b : next.a;
            final xi = pickXi(s.availableFor(f, you), formats[f]!.wicketCost);
            expect(xi.every((p) => s.squads[you]!.contains(p.id)), isTrue);
            playOut(s.startMatch(f, you, xi, opp));
            s.recordMatch();
            coached++;
          } else {
            s.simulateYourMatch();
          }
          // injured players of yours are replaced, as a coach would, to keep the squad full
          for (final p in s.squadFor(f, you)) {
            if (!s.fitness.available(p.id) && s.replacementsFor(f, you).isNotEmpty) {
              s.replace(you, p.id, s.replacementsFor(f, you).first.id);
            }
          }
          for (final t in comp.teams) {
            expect(s.squadFor(f, t), hasLength(15), reason: '$t squad');
          }
        }
        while (comp.next != null) {
          final x = comp.next!;
          comp.record(x, FixtureResult.of(s.makeMatch(f, x.a, x.b, x.seed).playAll()));
        }
        // ignore: avoid_print
        print(
          '${d.name} $f: coached $coached, played ${comp.fixtures.where((x) => x.played).length}, ${comp.outcome}, POS ${comp.playerOfSeries?.name} ${comp.playerOfSeries?.runs}r ${comp.playerOfSeries?.wickets}w, top ${runs0(comp)}',
        );
        expect(comp.finished, isTrue);
        expect(comp.outcome, isNotNull);
        expect(comp.playerOfSeries, isNotNull);
        final (runs, wkts) = comp.leaders();
        expect(runs, isNotEmpty);
        expect(wkts, isNotEmpty);
        for (final x in comp.fixtures.where((x) => x.played)) {
          expect(x.result!.best, isNotNull, reason: x.stage);
        }
        final back = GameSession.fromJson(jsonDecode(jsonEncode(s.toJson())) as Map<String, dynamic>, data);
        expect(back.comp!.leaders().$1.first.runs, runs.first.runs);
        s.endSeasonIfDone();
      }, timeout: const Timeout(Duration(minutes: 4)));
    }
  }
}

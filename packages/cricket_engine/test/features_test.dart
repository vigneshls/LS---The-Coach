import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:cricket_engine/cricket_engine.dart';
import 'package:test/test.dart';

Map<String, dynamic> _json(String p) => jsonDecode(File(p).readAsStringSync()) as Map<String, dynamic>;

final _pack = _json('assets/player_pack.json');
final _base = _json('assets/base_rates.json');
final _cal = _json('assets/calibration.json');
final _setup = <String, (Squads, BallModel)>{};

(Squads, BallModel) setupFor(String fmt) => _setup.putIfAbsent(fmt, () {
  final s = loadSquads(fmt, _pack);
  return (s, BallModel(fmt, s.means, _base, _cal));
});

List<Player> xi(String fmt, String nation) => pickXi(setupFor(fmt).$1.byNation[nation]!, formats[fmt]!.wicketCost);

Match make(
  String fmt,
  String a,
  String b,
  int seed, {
  MatchSetup setup = const MatchSetup(),
  Coach? coachA,
  Coach? coachB,
  Set<String>? manual,
}) => Match(
  fmt,
  a,
  xi(fmt, a),
  b,
  xi(fmt, b),
  setupFor(fmt).$2,
  seed: seed,
  setup: setup,
  coachA: coachA,
  coachB: coachB,
  manual: manual,
);

Match makeMaker(String fmt, String a, String b, int seed) => make(fmt, a, b, seed);

final t20 = formats['T20I']!, odi = formats['ODI']!, testRules = formats['Test']!;

void main() {
  group('A. custom fields', () {
    test('every preset is a legal field outside the powerplay', () {
      for (final p in FieldPreset.values) {
        final f = presetSetup(p, maxDeepFielders(t20, 10));
        expect(f.spots.length, 9, reason: p.name);
        expect(checkField(f, t20, 10), isNull, reason: p.name);
      }
    });

    test('presets keep to the powerplay limit on deep fielders', () {
      for (final p in FieldPreset.values) {
        final f = presetSetup(p, maxDeepFielders(t20, 2));
        expect(f.deepCount, lessThanOrEqualTo(2), reason: p.name);
        expect(checkField(f, t20, 2), isNull, reason: p.name);
      }
    });

    test('deep-fielder limits follow the format and the over', () {
      expect(maxDeepFielders(t20, 0), 2);
      expect(maxDeepFielders(t20, 12), 5);
      expect(maxDeepFielders(odi, 5), 2);
      expect(maxDeepFielders(odi, 20), 4);
      expect(maxDeepFielders(odi, 45), 5);
      expect(maxDeepFielders(testRules, 0), 9);
    });

    test('illegal fields are refused with a reason', () {
      final eight = FieldSetup(['slip1', 'gully', 'point', 'cover', 'midoff', 'midon', 'midwicket', 'fineleg']);
      expect(checkField(eight, t20, 10), contains('9'));
      final deep = FieldSetup([
        'slip1',
        'point',
        'cover',
        'midoff',
        'midon',
        'deeppoint',
        'longoff',
        'longon',
        'fineleg',
      ]);
      expect(checkField(deep, t20, 2), isNotNull, reason: 'four deep in the powerplay');
      expect(checkField(deep, t20, 10), isNull);
      final behind = FieldSetup([
        'legslip',
        'shortfine',
        'fineleg',
        'point',
        'cover',
        'midoff',
        'midon',
        'midwicket',
        'slip1',
      ]);
      expect(checkField(behind, t20, 10), isNotNull, reason: 'three behind square on the leg side');
    });

    test('attacking fields take more wickets, deep fields save runs', () {
      final attack = FieldSetup(['slip1', 'slip2', 'slip3', 'gully', 'shortleg', 'silly', 'point', 'midoff', 'midon']);
      final save = FieldSetup([
        'point',
        'cover',
        'midwicket',
        'deeppoint',
        'deepcover',
        'longoff',
        'longon',
        'deepmid',
        'deepsq',
      ]);
      expect(customFieldEffect(attack).$1, greaterThan(1));
      expect(customFieldEffect(save).$1, lessThan(1));
      expect(customFieldEffect(save).$2, lessThan(customFieldEffect(attack).$2));
    });

    test('a custom field is checked when it is called', () {
      final m = make('T20I', 'India', 'Australia', 3);
      final inn = m.current;
      final bowler = m.legalBowlers(inn).first;
      final bad = FieldSetup([
        'slip1',
        'point',
        'cover',
        'midoff',
        'midon',
        'deeppoint',
        'longoff',
        'longon',
        'fineleg',
      ]);
      expect(m.checkCall(inn, BowlingCall(bowler, FieldPreset.balanced, bad), 3), isNotNull);
      final good = presetSetup(FieldPreset.attacking, 2);
      expect(m.checkCall(inn, BowlingCall(bowler, FieldPreset.balanced, good), 3), isNull);
      m.playOver(call: BowlingCall(bowler, FieldPreset.balanced, good), aggression: 3);
      expect(m.current.events, isNotEmpty);
    });
  });

  group('B. bowling plans', () {
    final bat = xi('T20I', 'India').first, tail = xi('T20I', 'India').last;
    test('yorkers save runs at the death, bouncers trouble tail-enders', () {
      expect(planEffect(BowlingPlan.yorkers, 'death', bat).$2, lessThan(1));
      expect(
        planEffect(BowlingPlan.bouncers, 'middle', tail).$1,
        greaterThan(planEffect(BowlingPlan.bouncers, 'middle', bat).$1),
      );
      expect(planEffect(BowlingPlan.stock, 'middle', bat), (1.0, 1.0));
      expect(planWideFactor(BowlingPlan.wide), greaterThan(1));
    });

    test('the plan is recorded on every ball with a pitch position', () {
      final m = make('T20I', 'India', 'Australia', 5);
      final b = m.legalBowlers(m.current).first;
      m.playOver(call: BowlingCall(b, FieldPreset.balanced, null, BowlingPlan.yorkers), aggression: 3);
      for (final e in m.current.events) {
        expect(e.plan, BowlingPlan.yorkers.index);
        expect(e.length, inInclusiveRange(0, 1));
        expect(e.line, inInclusiveRange(-1, 1));
        expect(e.angle, inInclusiveRange(0, 2 * math.pi));
      }
    });

    test('yorkers concede fewer runs than bouncers at the death over many overs', () {
      int runs(BowlingPlan plan) {
        var total = 0;
        for (var seed = 0; seed < 60; seed++) {
          final m = make('T20I', 'India', 'Australia', seed);
          // bowl the computer's calls until over 16, then the chosen plan
          while (m.current.oversDone < 16 && !m.finished) {
            m.playOver();
          }
          if (m.finished || m.current.number != 1) continue;
          final inn = m.current;
          final b = m.legalBowlers(inn).reduce((x, y) => x.bowlRating > y.bowlRating ? x : y);
          final before = inn.runs;
          m.playOver(call: BowlingCall(b, FieldPreset.defensive, null, plan), aggression: 4);
          total += inn.runs - before;
        }
        return total;
      }

      expect(runs(BowlingPlan.yorkers), lessThan(runs(BowlingPlan.bouncers)));
    });
  });

  group('C. batter instructions', () {
    test('a batter who has not batted can be sent in next', () {
      final m = make('T20I', 'India', 'Australia', 4);
      final inn = m.current;
      final last = inn.order.last;
      expect(m.setNextBatter(last.id), isNull);
      expect(inn.order[inn.nextIn].id, last.id);
      expect(m.setNextBatter(inn.order[0].id), isNotNull, reason: 'already batting');
    });

    test('intents change how batters play', () {
      var hard = 0, anchor = 0;
      for (var seed = 0; seed < 40; seed++) {
        for (final intent in [1, -1]) {
          final m = make('T20I', 'India', 'Australia', seed);
          final ids = {for (final p in m.current.order) p.id: intent};
          for (var o = 0; o < 6 && !m.finished; o++) {
            m.playOver(intents: ids);
          }
          if (intent == 1) {
            hard += m.innings.first.runs;
          } else {
            anchor += m.innings.first.runs;
          }
        }
      }
      expect(hard, greaterThan(anchor));
    });
  });

  group('D. fitness, injuries and form', () {
    test('tired bowlers take fewer wickets and go for more', () {
      expect(fatigueEffect(t20, 3), (1.0, 1.0));
      final (w, r) = fatigueEffect(testRules, 9);
      expect(w, lessThan(1));
      expect(r, greaterThan(1));
      expect(injuryChance(testRules, 10), greaterThan(injuryChance(testRules, 2)));
    });

    test('injured bowlers sit out the rest of the match', () {
      var injuries = 0;
      for (var seed = 0; seed < 80 && injuries < 3; seed++) {
        final m = make('ODI', 'India', 'Australia', seed, setup: MatchSetup.full)..playAll();
        for (final id in m.injured) {
          injuries++;
          final name = [...m.teams.values.expand((t) => t)].firstWhere((p) => p.id == id).name;
          // after the injury line, that bowler bowls no more overs
          final events = m.innings.expand((i) => i.events).toList();
          final at = events.indexWhere((e) => e.text.contains(name) && e.text.contains('side strain'));
          if (at < 0) continue;
          final later = events.skip(at + 1).where((e) => e.bowler == name && e.innings == events[at].innings);
          expect(later, isEmpty, reason: '$name bowled after the injury');
        }
      }
      expect(injuries, greaterThan(0));
    });

    test('form shifts the numbers', () {
      final india = xi('T20I', 'India');
      int total(double f) {
        var t = 0;
        for (var seed = 0; seed < 30; seed++) {
          t += make(
            'T20I',
            'India',
            'Australia',
            seed,
            setup: MatchSetup(form: {for (final p in india) p.id: f}),
          ).playAll().innings.where((i) => i.batting == 'India').fold(0, (a, i) => a + i.runs);
        }
        return t;
      }

      expect(total(1.1), greaterThan(total(0.9)));
    });

    test('form moves after a match and stays in range; injuries keep players out', () {
      final book = FitnessBook();
      final m = make('ODI', 'India', 'Australia', 2, setup: MatchSetup.full)..playAll();
      book.afterMatch(m);
      expect(book.form.values.every((f) => f >= 0.9 && f <= 1.1), isTrue);
      expect(book.form.values.any((f) => f != 1.0), isTrue);
      book.out['x'] = 1;
      book.afterMatch(m);
      expect(book.available('x'), isTrue);
      final back = FitnessBook.fromJson(jsonDecode(jsonEncode(book.toJson())) as Map<String, dynamic>);
      expect(back.form, book.form);
    });
  });

  group('E. stats and records', () {
    test('career book adds up the scorecards', () {
      final book = CareerBook();
      final m = make('T20I', 'India', 'Australia', 9)..playAll();
      book.addMatch(m);
      final f = book.format('T20I');
      final runs = f.values.fold(0, (a, r) => a + r.runs);
      final scored = m.innings.where((i) => i.number <= 2).expand((i) => i.batterRuns.values).fold(0, (a, b) => a + b);
      expect(runs, scored);
      final wkts = f.values.fold(0, (a, r) => a + r.wickets);
      final taken = m.innings.where((i) => i.number <= 2).expand((i) => i.bowlerWkts.values).fold(0, (a, b) => a + b);
      expect(wkts, taken);
      expect(f.values.every((r) => r.matches == 1), isTrue);
      expect(book.records['T20I']!['highTotal']!.value, m.innings.take(2).map((i) => i.runs).reduce(math.max));
      final back = CareerBook.fromJson(jsonDecode(jsonEncode(book.toJson())) as Map<String, dynamic>);
      expect(back.format('T20I').length, f.length);
      expect(back.records['T20I']!['highTotal']!.text, book.records['T20I']!['highTotal']!.text);
    });

    test('records keep the best across matches', () {
      final book = CareerBook();
      var best = 0;
      for (var seed = 0; seed < 6; seed++) {
        final m = make('T20I', 'India', 'Australia', seed)..playAll();
        book.addMatch(m);
        best = math.max(best, m.innings.take(2).map((i) => i.runs).reduce(math.max));
      }
      expect(book.records['T20I']!['highTotal']!.value, best);
      expect(book.matchesPlayed, 6);
    });
  });

  group('F. pitch and weather', () {
    test('the report and the weather are drawn for your matches only', () {
      final off = make('T20I', 'India', 'Australia', 1);
      expect(off.weather, Weather.sunny);
      expect(off.showers, isFalse);
      final kinds = <Weather>{};
      for (var seed = 0; seed < 30; seed++) {
        final m = make('T20I', 'India', 'Australia', seed, setup: MatchSetup.full);
        kinds.add(m.weather);
        expect(m.pitchText, isNotEmpty);
      }
      expect(kinds.length, 3);
    });

    test('the extra rules leave the ball-by-ball draws alone when they are off', () {
      final a = make('T20I', 'India', 'Australia', 21)..playAll();
      final b = make('T20I', 'India', 'Australia', 21, setup: const MatchSetup())..playAll();
      expect(b.result, a.result);
      expect(b.innings.map((i) => i.runs), a.innings.map((i) => i.runs));
    });

    test('a match with every rule on replays exactly from its seed', () {
      final a = make('ODI', 'India', 'England', 33, setup: MatchSetup.full)..playAll();
      final b = make('ODI', 'India', 'England', 33, setup: MatchSetup.full)..playAll();
      expect(b.result, a.result);
      expect(
        b.innings.expand((i) => i.events).map((e) => e.text),
        a.innings.expand((i) => i.events).map((e) => e.text),
      );
    });

    test('the toss winner chooses', () {
      for (var seed = 0; seed < 8; seed++) {
        final probe = make('T20I', 'India', 'Australia', seed, setup: MatchSetup.full);
        final m = make('T20I', 'India', 'Australia', seed, setup: MatchSetup.full, manual: {probe.tossWinner});
        expect(m.pendingToss, isTrue);
        expect(() => m.playOver(), throwsStateError);
        m.decideToss(false);
        expect(m.batFirst, isNot(m.tossWinner));
        expect(m.tossLine, contains('chose to bowl'));
      }
    });
  });

  group('G. limited-overs rules', () {
    test('the rain rule lowers the target when overs are lost', () {
      expect(rainResources(50, 0), closeTo(1, 1e-9));
      expect(rainTarget(250, 50, 20, 2, 50, 50), 251);
      final cut = rainTarget(250, 50, 20, 2, 50, 40);
      expect(cut, lessThan(251));
      expect(cut, greaterThan(200));
      expect(rainTarget(250, 50, 20, 6, 50, 40), greaterThan(cut), reason: 'more wickets down, less resource lost');
    });

    test('rain shortens some chases and the result says so', () {
      var rained = 0;
      for (var seed = 0; seed < 60 && rained < 3; seed++) {
        final m = make('T20I', 'India', 'Australia', seed, setup: MatchSetup.full)..playAll();
        if (!m.rainApplied) continue;
        rained++;
        expect(m.innings[1].oversLimit, lessThan(20));
        expect(m.news.any((n) => n.contains('rain rule')), isTrue);
        if (m.innings.length == 2) expect(m.result, contains('rain rule'));
      }
      expect(rained, greaterThan(0));
    });

    test('a tie goes to a super over when it is on', () {
      Match? tie;
      for (var seed = 0; seed < 3000 && tie == null; seed++) {
        final m = make('T20I', 'India', 'Australia', seed, setup: const MatchSetup(superOver: true))..playAll();
        if (m.innings.length > 2) tie = m;
      }
      expect(tie, isNotNull, reason: 'no tie in 3000 matches');
      final m = tie!;
      final so = m.innings[2];
      expect(so.oversLimit, 1);
      expect(so.maxWickets, 2);
      expect(so.legalBalls, lessThanOrEqualTo(6));
      expect(so.batting, m.innings[1].batting, reason: 'the chasing side bats first in the super over');
      expect(m.result, contains('super over'));
      expect(FixtureResult.of(m).nrr.values.every((v) => v.$2 <= 120), isTrue, reason: 'NRR leaves it out');
    });

    test('a super over allows five deep fielders and one review', () {
      expect(maxDeepFielders(t20, 0, inningsOvers: 1), 5);
    });
  });

  group('H. captain and development', () {
    test('an experienced captain lifts the wicket chance a little', () {
      final p = xi('T20I', 'India');
      final capt = defaultCaptain(p);
      expect(p.every((x) => x.caps <= capt.caps), isTrue);
      expect(leadershipBonus(capt), inInclusiveRange(1.0, 1.03));
    });

    test('newcomers tend to improve and long-serving players to decline', () {
      double avg(int caps) {
        var t = 0.0;
        for (var i = 0; i < 50; i++) {
          t += Development.seasonChange(caps, 0, i / 49);
        }
        return t / 50;
      }

      expect(avg(5), greaterThan(0));
      expect(avg(200), lessThan(0));
      expect(avg(5), greaterThan(avg(60)));
    });

    test('a season changes skills and keeps them in range', () {
      final d = Development();
      final squad = xi('T20I', 'India');
      d.noteAppearances(squad.map((p) => p.id));
      d.endSeason(squad);
      expect(d.season, 2);
      for (final p in squad) {
        final (b, w) = d.skill[p.id]!;
        expect(b, inInclusiveRange(0.85, 1.15));
        expect(w, inInclusiveRange(0.85, 1.15));
        final q = d.apply(p);
        expect(q.id, p.id);
        expect(q.caps, greaterThan(p.caps));
      }
      final back = Development.fromJson(jsonDecode(jsonEncode(d.toJson())) as Map<String, dynamic>);
      expect(back.skill.length, d.skill.length);
    });
  });

  group('Commentary and difficulty', () {
    test('commentary varies and marks milestones', () {
      final lines = <String>{};
      var fifties = 0;
      for (var seed = 0; seed < 20; seed++) {
        final m = make('ODI', 'India', 'Australia', seed)..playAll();
        for (final e in m.innings.expand((i) => i.events)) {
          lines.add(e.text.split(':').last.trim());
          if (e.text.contains('Fifty for')) fifties++;
        }
      }
      expect(lines.length, greaterThan(40));
      expect(fifties, greaterThan(0));
    });

    test('a hard computer coach with the edge beats an easy one more often than not', () {
      var hardWins = 0, decided = 0;
      for (var seed = 0; seed < 80; seed++) {
        final hardFirst = seed.isEven;
        final a = hardFirst ? const AiCoach(Difficulty.hard) : const AiCoach(Difficulty.easy);
        final b = hardFirst ? const AiCoach(Difficulty.easy) : const AiCoach(Difficulty.hard);
        final hardTeam = hardFirst ? 'India' : 'Australia';
        final easyTeam = hardFirst ? 'Australia' : 'India';
        final m = make(
          'T20I',
          'India',
          'Australia',
          seed,
          coachA: a,
          coachB: b,
          setup: MatchSetup(edge: {hardTeam: difficultyEdge, easyTeam: -difficultyEdge}),
        )..playAll();
        if (m.winner == null) continue;
        decided++;
        if (m.winner == hardTeam) hardWins++;
      }
      expect(hardWins / decided, greaterThan(0.55));
    });
  });

  group('Franchise league', () {
    final pool = [for (final n in setupFor('T20I').$1.byNation.values) ...n];
    final byId = {for (final p in pool) p.id: p};

    test('eight original franchises', () {
      expect(franchises.length, 8);
      expect(franchises.map((f) => f.short).toSet().length, 8);
      expect(tournamentById('franchise'), franchiseLeagueDef);
    });

    test('the auction fills every squad within budget', () {
      final a = Auction.start(pool, 'Harbour Hawks', 11)..autoFinish();
      final seen = <String>{};
      for (final t in a.teams) {
        final s = a.squad(t);
        expect(s.length, inInclusiveRange(Auction.minSquad, Auction.maxSquad), reason: t);
        expect(a.budget[t], greaterThanOrEqualTo(0), reason: t);
        expect(s.where((p) => p.bowls).length, greaterThanOrEqualTo(5), reason: t);
        for (final p in s) {
          expect(seen.add(p.id), isTrue, reason: '${p.name} bought twice');
        }
        expect(() => pickXi(s, t20.wicketCost), returnsNormally);
      }
    });

    test('bidding: you lead or a computer side outbids you', () {
      final a = Auction.start(pool, 'Hill Tigers', 5);
      final p = a.current!;
      final next = a.yourNextBid!;
      a.bid();
      if (a.leader == 'Hill Tigers') {
        expect(a.price, next);
      } else {
        expect(a.price, greaterThan(next));
      }
      a.settle();
      expect(a.lot, 1);
      expect(a.log.first, contains(p.name));
      final back = Auction.fromJson(jsonDecode(jsonEncode(a.toJson())) as Map<String, dynamic>, byId);
      expect(back.lot, a.lot);
      expect(back.squads, a.squads);
      expect(back.leader, a.leader);
      expect(back.price, a.price);
    });

    test('a franchise season plays to a champion', () {
      final s = FranchiseSeason.start(pool, 'River Kings', 8);
      s.auction.autoFinish();
      final c = s.startLeague();
      Match mk(String fmt, String a, String b, int seed) => Match(
        fmt,
        a,
        pickXi(s.squad(a), t20.wicketCost),
        b,
        pickXi(s.squad(b), t20.wicketCost),
        setupFor('T20I').$2,
        seed: seed,
      );
      var guard = 0;
      while (guard++ < 100) {
        final f = c.simulateToYourMatch(mk);
        if (f == null) break;
        c.record(f, FixtureResult.of(mk(c.format, f.a, f.b, f.seed).playAll()));
      }
      expect(c.finished, isTrue);
      expect(c.outcome, contains('Franchise League'));
      final back = FranchiseSeason.fromJson(jsonDecode(jsonEncode(s.toJson())) as Map<String, dynamic>, byId);
      expect(back.league!.finished, isTrue);
    });
  });
}

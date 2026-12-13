import 'dart:math' as math;

import 'data.dart';
import 'match.dart';

double bowlingValue(FormatRules rules, Player p) => rules.wicketCost * p.wpb - p.crpb;

/// Greedy check: can the remaining overs be bowled with no bowler twice in a row?
bool canFinish(int remainingOvers, Map<String, int> quotas, String? last) {
  final q = Map.of(quotas);
  var prev = last;
  for (var i = 0; i < remainingOvers; i++) {
    String? best;
    q.forEach((b, n) {
      if (n > 0 && b != prev && (best == null || n > q[best]!)) best = b;
    });
    if (best == null) return false;
    q[best!] = q[best]! - 1;
    prev = best;
  }
  return true;
}

/// The computer coach. Port of engine_py/cricket_engine/ai.py.
class AiCoach extends Coach {
  const AiCoach();

  @override
  BowlingCall bowling(Match match, Innings inn) => BowlingCall(chooseBowler(match, inn), chooseField(match, inn));

  @override
  int batting(Match match, Innings inn) => chooseAggression(match, inn);

  Player chooseBowler(Match match, Innings inn) {
    final rules = match.rules;
    if (rules.isTest) return _testBowler(match, inn);
    final xi = match.teams[inn.bowling]!;
    final over = inn.oversDone;
    final remaining = rules.overs - over;
    var pool = xi.where((p) => p.bowls).toList();
    if (pool.isEmpty) pool = List.of(xi);
    if (pool.length < 5) {
      final extra = xi.where((p) => !pool.contains(p)).toList()..sort((a, b) => a.crpb.compareTo(b.crpb));
      pool = [...pool, ...extra.take(5 - pool.length)];
    }
    final quotas = {for (final p in pool) p.id: rules.bowlerCap - (inn.bowlerOvers[p.id] ?? 0)};
    final ph = rules.phaseOf(over);
    final ranked = List.of(pool)..sort((a, b) => bowlingValue(rules, b).compareTo(bowlingValue(rules, a)));
    for (final p in ranked) {
      if (quotas[p.id]! <= 0 || p.id == inn.lastBowler) continue;
      // keep the best bowler's last over for the death unless it is the death now
      if (ph != 'death' && identical(p, ranked.first) && quotas[p.id]! <= 1 && remaining > 1) continue;
      final q = Map.of(quotas);
      q[p.id] = q[p.id]! - 1;
      if (canFinish(remaining - 1, q, p.id)) return p;
    }
    final all = List.of(xi)..sort((a, b) => a.crpb.compareTo(b.crpb));
    for (final p in all) {
      if (rules.bowlerCap - (inn.bowlerOvers[p.id] ?? 0) > 0 && p.id != inn.lastBowler) return p;
    }
    throw StateError('no legal bowler available');
  }

  /// Tests have no bowler cap, so rotate: the best bowler who is not tired from the last 12 overs.
  Player _testBowler(Match match, Innings inn) {
    final xi = match.teams[inn.bowling]!;
    var pool = xi.where((p) => p.bowls).toList();
    if (pool.length < 4) pool = List.of(xi);
    final recent = inn.overBowlers.length > 12 ? inn.overBowlers.sublist(inn.overBowlers.length - 12) : inn.overBowlers;
    double score(Player p) => bowlingValue(match.rules, p) - 0.05 * recent.where((id) => id == p.id).length;
    final legal = pool.where((p) => p.id != inn.lastBowler).toList()..sort((a, b) => score(b).compareTo(score(a)));
    if (legal.isNotEmpty) return legal.first;
    return xi.firstWhere((p) => p.id != inn.lastBowler);
  }

  @override
  bool declares(Match match, Innings inn) {
    final lead = match.runsOf(inn.batting) - match.runsOf(inn.bowling);
    final oversLeft = match.matchBallsLeft / 6;
    switch (inn.number) {
      case 1:
        return inn.runs >= 600 || (inn.runs >= 500 && inn.oversDone >= 150);
      case 2:
        return lead >= 150 && inn.runs >= 550;
      case 3:
        // set a target and leave time to bowl the other side out
        return oversLeft >= 30 && (lead >= 500 || (lead >= 250 && lead >= 3.2 * oversLeft));
      default:
        return false;
    }
  }

  @override
  bool enforceFollowOn(Match match, int lead) => lead >= 250 || match.matchBallsLeft / 6 < 250;

  int _testAggression(Match match, Innings inn) {
    final ph = match.rules.phaseOf(inn.oversDone);
    final par = match.model.expectedRpb(ph);
    final inHand = 10 - inn.wickets;
    var level = 3;
    if (inn.number == 4) {
      final left = match.matchBallsLeft;
      final rrr = left <= 0 ? 0.0 : (inn.target! - inn.runs) / left;
      if (rrr > par * 1.5) {
        level = inHand <= 3 ? 1 : 2; // play for the draw
      } else if (rrr > par * 1.1) {
        level = 4;
      }
    } else if (inn.number == 3 && match.runsOf(inn.batting) - match.runsOf(inn.bowling) >= 150) {
      level = 4; // quick runs before a declaration
    } else if (inHand <= 3) {
      level = 2;
    }
    return level;
  }

  /// Balanced by default; attack when the batting side is in trouble, defend when it is running away.
  FieldPreset chooseField(Match match, Innings inn) {
    final balls = inn.legalBalls;
    if (balls >= 12) {
      final rpb = inn.runs / balls;
      final ph = match.rules.phaseOf(inn.oversDone);
      if (inn.wickets >= 5 && inn.oversDone < match.rules.overs * 0.6) return FieldPreset.attacking;
      if (rpb > 1.25 * match.model.expectedRpb(ph)) return FieldPreset.defensive;
    }
    return FieldPreset.balanced;
  }

  int chooseAggression(Match match, Innings inn) {
    final rules = match.rules;
    if (rules.isTest) return _testAggression(match, inn);
    final ph = rules.phaseOf(inn.oversDone);
    var level = 3;
    final inHand = 10 - inn.wickets;
    final ballsLeft = rules.overs * 6 - inn.legalBalls;
    if (inHand <= 4 && ballsLeft > 12) level -= 1;
    if (inHand <= 2 && ballsLeft > 24) level -= 1;
    if (ph == 'death' && inHand >= 7) level += 1;
    if (inn.target != null && ballsLeft > 0) {
      final rrr = (inn.target! - inn.runs) / ballsLeft;
      final par = match.model.expectedRpb(ph);
      if (rrr > par * 1.3) level += 1;
      if (rrr > par * 1.7) level += 1;
      if (rrr < par * 0.75) level -= 1;
    }
    return math.max(1, math.min(5, level));
  }
}

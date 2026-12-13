/// What lasts between matches: career stats and records, form, injuries that keep a player out,
/// captains, and squads that develop from season to season.
library;

import 'dart:math' as math;

import 'coaching.dart';
import 'data.dart';
import 'match.dart';

/// One player's career figures in one format, from the matches played in this game.
class PlayerRecord {
  String name, nation;
  int matches = 0, innings = 0, notOuts = 0, runs = 0, balls = 0, high = 0, fifties = 0, hundreds = 0;
  int fours = 0, sixes = 0;
  bool highNotOut = false;
  int ballsBowled = 0, runsConceded = 0, wickets = 0, bestW = 0, bestR = 0, fiveFors = 0;
  PlayerRecord(this.name, this.nation);

  double? get average => innings - notOuts <= 0 ? null : runs / (innings - notOuts);
  double? get strikeRate => balls == 0 ? null : 100 * runs / balls;
  double? get bowlingAverage => wickets == 0 ? null : runsConceded / wickets;
  double? get economy => ballsBowled == 0 ? null : 6 * runsConceded / ballsBowled;
  String get best => bestW == 0 && bestR == 0 ? '-' : '$bestW/$bestR';
  String get highText => matches == 0 ? '-' : '$high${highNotOut ? '*' : ''}';

  Map<String, dynamic> toJson() => {
    'n': name,
    'c': nation,
    'v': [
      matches,
      innings,
      notOuts,
      runs,
      balls,
      high,
      fifties,
      hundreds,
      fours,
      sixes,
      highNotOut ? 1 : 0,
      ballsBowled,
      runsConceded,
      wickets,
      bestW,
      bestR,
      fiveFors,
    ],
  };

  factory PlayerRecord.fromJson(Map<String, dynamic> j) {
    final r = PlayerRecord(j['n'] as String, j['c'] as String);
    final v = (j['v'] as List).cast<int>();
    r
      ..matches = v[0]
      ..innings = v[1]
      ..notOuts = v[2]
      ..runs = v[3]
      ..balls = v[4]
      ..high = v[5]
      ..fifties = v[6]
      ..hundreds = v[7]
      ..fours = v[8]
      ..sixes = v[9]
      ..highNotOut = v[10] == 1
      ..ballsBowled = v[11]
      ..runsConceded = v[12]
      ..wickets = v[13]
      ..bestW = v[14]
      ..bestR = v[15]
      ..fiveFors = v[16];
    return r;
  }
}

/// A record and the line that describes it, such as 245 and "India 245/4 v Australia".
class RecordLine {
  final int value;
  final String text;
  const RecordLine(this.value, this.text);
  Map<String, dynamic> toJson() => {'v': value, 't': text};
  factory RecordLine.fromJson(Map<String, dynamic> j) => RecordLine(j['v'] as int, j['t'] as String);
}

/// Career stats and records for every match you play, by format.
class CareerBook {
  CareerBook();
  final Map<String, Map<String, PlayerRecord>> players = {};
  final Map<String, Map<String, RecordLine>> records = {};
  int matchesPlayed = 0;

  static const recordNames = {
    'highTotal': 'Highest team total',
    'lowTotal': 'Lowest all-out total',
    'bestBat': 'Best innings',
    'bestBowl': 'Best bowling',
  };

  Map<String, PlayerRecord> format(String f) => players.putIfAbsent(f, () => {});

  void _record(String fmt, String key, int value, String text, {bool lower = false}) {
    final r = records.putIfAbsent(fmt, () => {});
    final old = r[key];
    if (old == null || (lower ? value < old.value : value > old.value)) r[key] = RecordLine(value, text);
  }

  /// Adds a finished match: both XIs' figures, and any new records.
  void addMatch(Match m) {
    final fmt = m.rules.name;
    final book = format(fmt);
    matchesPlayed++;
    final byName = <String, Player>{};
    for (final t in m.teams.values) {
      for (final p in t) {
        byName[p.name] = p;
        book.putIfAbsent(p.id, () => PlayerRecord(p.name, p.nation))
          ..name = p.name
          ..matches += 1;
      }
    }
    for (final inn in m.innings) {
      if (!m.rules.isTest && inn.number > 2) continue; // super overs are not in the figures
      final opp = inn.bowling;
      if (inn.legalBalls > 0 || inn.runs > 0) {
        _record(fmt, 'highTotal', inn.runs, '${inn.batting} ${inn.runs}/${inn.wickets} v $opp');
        if (m.allOut(inn)) _record(fmt, 'lowTotal', inn.runs, '${inn.batting} ${inn.runs} all out v $opp', lower: true);
      }
      for (final p in inn.order) {
        final batted = inn.batterBalls.containsKey(p.id) || inn.out.contains(p.id);
        if (!batted) continue;
        final r = book[p.id]!;
        final runs = inn.batterRuns[p.id] ?? 0, balls = inn.batterBalls[p.id] ?? 0;
        final out = inn.out.contains(p.id);
        r.innings++;
        if (!out) r.notOuts++;
        r.runs += runs;
        r.balls += balls;
        if (runs > r.high || (runs == r.high && !out)) {
          r.high = runs;
          r.highNotOut = !out;
        }
        if (runs >= 100) {
          r.hundreds++;
        } else if (runs >= 50) {
          r.fifties++;
        }
        _record(fmt, 'bestBat', runs, '${p.name} $runs${out ? '' : '*'} ($balls) for ${inn.batting} v $opp');
      }
      for (final e in inn.events) {
        final p = byName[e.batter];
        if (p == null) continue;
        if (e.runsBatter == 4 && e.extraType != 'bye') book[p.id]!.fours++;
        if (e.runsBatter == 6) book[p.id]!.sixes++;
      }
      final balls = <String, int>{};
      for (final e in inn.events) {
        if (e.legal) balls[e.bowler] = (balls[e.bowler] ?? 0) + 1;
      }
      for (final p in m.teams[inn.bowling]!) {
        if (!inn.bowlerOvers.containsKey(p.id)) continue;
        final r = book[p.id]!;
        final w = inn.bowlerWkts[p.id] ?? 0, runs = inn.bowlerRuns[p.id] ?? 0;
        r.ballsBowled += balls[p.name] ?? 0;
        r.runsConceded += runs;
        r.wickets += w;
        if (w >= 5) r.fiveFors++;
        if (w > r.bestW || (w == r.bestW && runs < r.bestR)) {
          r.bestW = w;
          r.bestR = runs;
        }
        if (w > 0) _record(fmt, 'bestBowl', w * 1000 - runs, '${p.name} $w/$runs for ${inn.bowling} v ${inn.batting}');
      }
    }
  }

  /// "5/23" from a best-bowling record value.
  static String bowlingFigure(RecordLine r) => r.text;

  Map<String, dynamic> toJson() => {
    'm': matchesPlayed,
    'p': {
      for (final f in players.entries) f.key: {for (final e in f.value.entries) e.key: e.value.toJson()},
    },
    'r': {
      for (final f in records.entries) f.key: {for (final e in f.value.entries) e.key: e.value.toJson()},
    },
  };

  factory CareerBook.fromJson(Map<String, dynamic> j) {
    final b = CareerBook()..matchesPlayed = (j['m'] as int?) ?? 0;
    (j['p'] as Map<String, dynamic>? ?? const {}).forEach((f, m) {
      b.players[f] = {
        for (final e in (m as Map<String, dynamic>).entries)
          e.key: PlayerRecord.fromJson(e.value as Map<String, dynamic>),
      };
    });
    (j['r'] as Map<String, dynamic>? ?? const {}).forEach((f, m) {
      b.records[f] = {
        for (final e in (m as Map<String, dynamic>).entries)
          e.key: RecordLine.fromJson(e.value as Map<String, dynamic>),
      };
    });
    return b;
  }
}

/// Form and fitness across a series, tournament or season.
class FitnessBook {
  FitnessBook();

  /// Form by player id: 0.9 (poor) to 1.1 (in top form). Missing means 1.
  final Map<String, double> form = {};

  /// Matches each injured player still has to miss.
  final Map<String, int> out = {};

  bool available(String id) => (out[id] ?? 0) <= 0;

  /// After a finished match: form moves with how each player did against their usual numbers,
  /// injuries from the match keep the player out of the next one or two, and others heal.
  ///
  /// With [squads], only those players' injuries heal and form fades (a computer-v-computer
  /// fixture does not heal a player whose team was not in it).
  void afterMatch(Match m, {Set<String>? squads}) {
    bool mine(String id) => squads == null || squads.contains(id);
    final playedIds = <String>{};
    final perf = <String, double>{};
    for (final inn in m.innings) {
      if (!m.rules.isTest && inn.number > 2) continue;
      for (final p in inn.order) {
        final balls = inn.batterBalls[p.id] ?? 0;
        if (balls == 0 && !inn.out.contains(p.id)) continue;
        final runs = inn.batterRuns[p.id] ?? 0;
        // runs against what an average innings of this length would bring, and a cheap dismissal
        var s = (runs - balls * p.rpb) / 25;
        if (inn.out.contains(p.id) && balls < 10) s -= 0.4;
        if (runs >= 50) s += 0.5;
        perf[p.id] = (perf[p.id] ?? 0) + s;
      }
      for (final p in m.teams[inn.bowling]!) {
        final overs = inn.bowlerOvers[p.id] ?? 0;
        if (overs == 0) continue;
        final w = inn.bowlerWkts[p.id] ?? 0, runs = inn.bowlerRuns[p.id] ?? 0;
        final s = (w - overs * 6 * p.wpb) * 0.6 + (overs * 6 * p.crpb - runs) / 25;
        perf[p.id] = (perf[p.id] ?? 0) + s;
      }
    }
    for (final t in m.teams.values) {
      for (final p in t) {
        playedIds.add(p.id);
      }
    }
    for (final id in playedIds) {
      final old = form[id] ?? 1.0;
      final delta = 0.03 * (perf[id] ?? 0).clamp(-1.5, 1.5);
      form[id] = (1 + 0.6 * (old - 1) + delta).clamp(0.9, 1.1).toDouble();
    }
    form.updateAll((id, f) => playedIds.contains(id) || !mine(id) ? f : 1 + 0.8 * (f - 1));
    out.updateAll((id, n) => mine(id) ? n - 1 : n);
    out.removeWhere((id, n) => n <= 0);
    for (final id in m.injured) {
      if (m.setup.injured.contains(id)) continue;
      out[id] = 1 + (hashRand(id.hashCode, m.matchBalls) < 0.4 ? 1 : 0);
    }
  }

  /// "In form", "Out of form" or null.
  String? label(String id) {
    final f = form[id] ?? 1;
    if (f >= 1.04) return 'In form';
    if (f <= 0.96) return 'Out of form';
    return null;
  }

  Map<String, dynamic> toJson() => {'f': form, 'o': out};
  factory FitnessBook.fromJson(Map<String, dynamic> j) {
    final b = FitnessBook();
    (j['f'] as Map? ?? const {}).forEach((k, v) => b.form[k as String] = (v as num).toDouble());
    (j['o'] as Map? ?? const {}).forEach((k, v) => b.out[k as String] = v as int);
    return b;
  }
}

/// How players develop across seasons. Player ages are not in the data, so experience stands in
/// for age: newcomers (fewer than 20 international matches) tend to improve, regulars hold steady,
/// and long-serving players (over 120) slowly decline. Players you pick often improve a little more.
class Development {
  Development();
  int season = 1;

  /// Batting and bowling multipliers by player id (see [Player.adjusted]).
  final Map<String, (double, double)> skill = {};

  /// Matches added to each player's experience by the seasons played in this game.
  final Map<String, int> extraCaps = {};

  /// Your captain for each nation or franchise, by player id.
  final Map<String, String> captains = {};

  /// Matches each player played for you this season.
  final Map<String, int> appearances = {};

  Player apply(Player p) {
    final s = skill[p.id];
    final extra = extraCaps[p.id] ?? 0;
    if (s == null && extra == 0) return p;
    final a = p.adjusted(bat: s?.$1 ?? 1, bowl: s?.$2 ?? 1);
    return Player(
      a.id,
      a.name,
      a.nation,
      a.rpb,
      a.opb,
      a.crpb,
      a.wpb,
      a.batRating,
      a.bowlRating,
      a.fictional,
      caps: p.caps + extra,
    );
  }

  void noteAppearances(Iterable<String> ids) {
    for (final id in ids) {
      appearances[id] = (appearances[id] ?? 0) + 1;
    }
  }

  /// Change in skill over one season for a player with [caps] matches of experience.
  static double seasonChange(int caps, int appearances, double luck) {
    double base;
    if (caps < 20) {
      base = 0.02 + 0.02 * luck;
    } else if (caps <= 120) {
      base = -0.01 + 0.025 * luck;
    } else {
      base = -0.03 + 0.02 * luck;
    }
    return base + 0.004 * math.min(appearances, 5);
  }

  /// Ends a season: every player in [squads] develops, then appearances reset. Returns the
  /// biggest movers as lines for the season summary.
  List<String> endSeason(Iterable<Player> squads) {
    final movers = <(double, String)>[];
    for (final p in squads) {
      final caps = p.caps + (extraCaps[p.id] ?? 0);
      final luck = hashRand(p.id.hashCode, season);
      final d = seasonChange(caps, appearances[p.id] ?? 0, luck);
      final (b, w) = skill[p.id] ?? (1.0, 1.0);
      final nb = (b * (1 + d)).clamp(0.85, 1.15).toDouble();
      final nw = p.bowls ? (w * (1 + d)).clamp(0.85, 1.15).toDouble() : w;
      skill[p.id] = (nb, nw);
      extraCaps[p.id] = (extraCaps[p.id] ?? 0) + 10 + (appearances[p.id] ?? 0);
      if (d.abs() >= 0.02) movers.add((d, '${p.name} ${d > 0 ? 'improved' : 'declined'} (${(100 * d).round()}%)'));
    }
    appearances.clear();
    season++;
    movers.sort((a, b) => b.$1.abs().compareTo(a.$1.abs()));
    return movers.take(6).map((m) => m.$2).toList();
  }

  Map<String, dynamic> toJson() => {
    's': season,
    'k': {
      for (final e in skill.entries) e.key: [e.value.$1, e.value.$2],
    },
    'x': extraCaps,
    'c': captains,
    'a': appearances,
  };

  factory Development.fromJson(Map<String, dynamic> j) {
    final d = Development()..season = (j['s'] as int?) ?? 1;
    (j['k'] as Map? ?? const {}).forEach((k, v) {
      final l = v as List;
      d.skill[k as String] = ((l[0] as num).toDouble(), (l[1] as num).toDouble());
    });
    (j['x'] as Map? ?? const {}).forEach((k, v) => d.extraCaps[k as String] = v as int);
    (j['c'] as Map? ?? const {}).forEach((k, v) => d.captains[k as String] = v as String);
    (j['a'] as Map? ?? const {}).forEach((k, v) => d.appearances[k as String] = v as int);
    return d;
  }
}

/// The captain the computer picks: the most experienced player in the XI.
Player defaultCaptain(List<Player> xi) => xi.reduce((a, b) => b.caps > a.caps ? b : a);

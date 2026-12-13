/// Players, formats and the numbers the engine is calibrated with.
///
/// Port of the Python reference engine (engine_py/cricket_engine/engine.py).
/// Player data: Cricsheet (cricsheet.org), Open Data Commons Attribution License 1.0.
library;

class FormatRules {
  final String name;
  final int overs;
  final int bowlerCap;
  final int powerplayEnd;
  final int middleEnd;
  final double wicketCost;

  /// Innings per side (1 for limited overs, 2 for Tests).
  final int inningsPerSide;

  /// Overs in the whole match, 0 when only [overs] per innings limits play. A Test is 5 days of 90.
  final int matchOvers;
  final int oversPerDay;

  /// A side that leads by at least this after the first two innings may make the other follow on.
  final int followOnMargin;
  const FormatRules(
    this.name,
    this.overs,
    this.bowlerCap,
    this.powerplayEnd,
    this.middleEnd,
    this.wicketCost, {
    this.inningsPerSide = 1,
    this.matchOvers = 0,
    this.oversPerDay = 0,
    this.followOnMargin = 0,
  });

  bool get isTest => inningsPerSide == 2;

  String phaseOf(int over) => over < powerplayEnd ? 'powerplay' : (over < middleEnd ? 'middle' : 'death');
}

const Map<String, FormatRules> formats = {
  'T20I': FormatRules('T20I', 20, 4, 6, 15, 6.0),
  'ODI': FormatRules('ODI', 50, 10, 10, 40, 12.0),
  // Tests: no innings limit or bowler cap, 450 overs in 5 days, follow-on at 200.
  // Phases: overs 0-19 of an innings (new ball), 20-79, 80+ (second new ball).
  'Test': FormatRules(
    'Test',
    450,
    1000,
    20,
    80,
    20.0,
    inningsPerSide: 2,
    matchOvers: 450,
    oversPerDay: 90,
    followOnMargin: 200,
  ),
};

const List<String> nations = [
  'India',
  'Australia',
  'England',
  'South Africa',
  'New Zealand',
  'Pakistan',
  'Sri Lanka',
  'West Indies',
  'Bangladesh',
  'Afghanistan',
  'Zimbabwe',
  'Ireland',
];

enum FieldPreset { attacking, balanced, defensive }

/// Multipliers on (wicket chance, expected runs).
const Map<FieldPreset, (double, double)> fieldEffect = {
  FieldPreset.attacking: (1.12, 1.05),
  FieldPreset.balanced: (1.0, 1.0),
  FieldPreset.defensive: (0.88, 0.94),
};
const Map<int, (double, double)> aggressionEffect = {
  1: (0.60, 0.80),
  2: (0.80, 0.90),
  3: (1.0, 1.0),
  4: (1.25, 1.10),
  5: (1.60, 1.22),
};

const List<String> stateBuckets = ['0-1', '2-3', '4-5', '6-7', '8-9'];

String stateKey(int innings, String phase, int wicketsDown) =>
    '$innings|$phase|${stateBuckets[(wicketsDown > 9 ? 9 : wicketsDown) ~/ 2]}';

class Player {
  final String id;
  final String name;
  final String nation;
  final double rpb; // batting runs per ball
  final double opb; // batting dismissals per ball
  final double crpb; // bowling runs conceded per legal ball
  final double wpb; // bowling wickets per legal ball
  final int batRating;
  final int bowlRating; // 0 when not a regular bowler
  final bool fictional;

  /// International matches in the data window (used for captaincy and development).
  final int caps;
  const Player(
    this.id,
    this.name,
    this.nation,
    this.rpb,
    this.opb,
    this.crpb,
    this.wpb,
    this.batRating,
    this.bowlRating,
    this.fictional, {
    this.caps = 0,
  });

  /// A copy with a new name or nation, or with batting ([bat]) and bowling ([bowl]) made better (> 1)
  /// or worse (< 1). Better batting scores faster and gets out less; better bowling concedes fewer
  /// runs and takes more wickets. Ratings move with the multipliers.
  Player adjusted({String? name, String? nation, double bat = 1, double bowl = 1}) => Player(
    id,
    name ?? this.name,
    nation ?? this.nation,
    rpb * bat,
    opb / bat,
    crpb / bowl,
    wpb * bowl,
    (batRating * bat).round().clamp(1, 99),
    bowlRating == 0 ? 0 : (bowlRating * bowl).round().clamp(1, 99),
    fictional,
    caps: caps,
  );

  /// Stats as a list, so a saved match can rebuild exactly the players it was played with.
  List<Object> toList() => [id, name, nation, rpb, opb, crpb, wpb, batRating, bowlRating, fictional, caps];
  factory Player.fromList(List l) => Player(
    l[0] as String,
    l[1] as String,
    l[2] as String,
    (l[3] as num).toDouble(),
    (l[4] as num).toDouble(),
    (l[5] as num).toDouble(),
    (l[6] as num).toDouble(),
    l[7] as int,
    l[8] as int,
    l[9] as bool,
    caps: l.length > 10 ? l[10] as int : 0,
  );

  bool get bowls => bowlRating > 0;
  double batValue(double wicketCost) => rpb - wicketCost * opb;

  @override
  String toString() => name;
}

class Means {
  final double rpb, opb, crpb, wpb;
  const Means(this.rpb, this.opb, this.crpb, this.wpb);
}

class Squads {
  final Map<String, List<Player>> byNation;
  final Means means;
  Squads(this.byNation, this.means);
}

double _d(Object? v) => (v as num).toDouble();

/// The smallest nation list a format has: room for a 15-player tournament squad and a few outside it
/// for injury replacements.
const poolSize = 18;

/// Nation squads for a format from a decoded player pack (player_pack.json).
Squads loadSquads(String format, Map<String, dynamic> pack) {
  final block = pack['formats'][format] as Map<String, dynamic>;
  final s = block['summary'] as Map<String, dynamic>;
  final opb = 1 / _d(s['mean_balls_per_dismissal']);
  final means = Means(
    _d(s['mean_runs_per_ball']),
    opb,
    _d(s['mean_econ']) / 6,
    s['mean_wickets_per_ball'] != null ? _d(s['mean_wickets_per_ball']) : opb * 0.96,
  );
  final squads = <String, List<Player>>{};
  final seen = <String>{};
  final rows = List<Map<String, dynamic>>.from(block['players'] as List);
  // active players first (oldest last match first, as in the reference engine), then inactive
  int key(Map r) => r['active'] == true ? 0 : 1;
  rows.sort((a, b) {
    final k = key(a).compareTo(key(b));
    return k != 0 ? k : ((a['last_match'] ?? '') as String).compareTo((b['last_match'] ?? '') as String);
  });
  for (final r in rows) {
    final nation = r['nation'] as String;
    final squad = squads.putIfAbsent(nation, () => []);
    if (squad.length >= 14 && r['active'] != true) continue;
    seen.add(r['id'] as String);
    double rpb, opbP, crpb, wpb;
    int br;
    if (r['bat_sr'] != null) {
      rpb = _d(r['bat_sr']) / 100;
      opbP = 1 / _d(r['bat_bpd']);
    } else {
      rpb = means.rpb * 0.7;
      opbP = means.opb * 2.2;
    }
    if (r['bowl_econ'] != null) {
      crpb = _d(r['bowl_econ']) / 6;
      wpb = 1 / _d(r['bowl_sr']);
      br = (r['bowl_rating'] as num).toInt();
    } else {
      crpb = means.crpb * 1.25;
      wpb = means.wpb * 0.5;
      br = 0;
    }
    squad.add(
      Player(
        r['id'] as String,
        r['name'] as String,
        nation,
        rpb,
        opbP,
        crpb,
        wpb,
        (r['bat_rating'] as num?)?.toInt() ?? 40,
        br,
        r['fictional'] == true,
        caps: (r['matches'] as num?)?.toInt() ?? 0,
      ),
    );
  }
  // fringe players: short squads borrow active players from other formats with default numbers
  for (final other in (pack['formats'] as Map<String, dynamic>).keys) {
    if (other == format) continue;
    final orows = List<Map<String, dynamic>>.from(pack['formats'][other]['players'] as List)
      ..sort((a, b) => ((b['last_match'] ?? '') as String).compareTo((a['last_match'] ?? '') as String));
    for (final r in orows) {
      final squad = squads.putIfAbsent(r['nation'] as String, () => []);
      if (seen.contains(r['id']) || squad.length >= poolSize || r['active'] != true) continue;
      seen.add(r['id'] as String);
      final bats = r['bat_sr'] != null && ((r['bat_rating'] as num?) ?? 0) >= 55;
      final bowls = r['bowl_econ'] != null;
      squad.add(
        Player(
          r['id'] as String,
          r['name'] as String,
          r['nation'] as String,
          means.rpb * (bats ? 0.92 : 0.7),
          means.opb * (bats ? 1.15 : 2.2),
          means.crpb * (bowls ? 1.08 : 1.25),
          means.wpb * (bowls ? 0.85 : 0.5),
          bats ? 50 : 40,
          bowls ? 50 : 0,
          r['fictional'] == true,
          caps: (r['matches'] as num?)?.toInt() ?? 0,
        ),
      );
    }
  }
  return Squads(squads, means);
}

/// Simple selector: 6 best batters, then 5 best bowlers, in batting order.
List<Player> pickXi(List<Player> players, double wicketCost) {
  double v(Player p) => p.batValue(wicketCost);
  final batters = players.where((p) => p.batRating > 40 && !(p.bowls && p.batRating < 55)).toList()
    ..sort((a, b) => v(b).compareTo(v(a)));
  final xi = batters.take(6).toList();
  final bowlers = players.where((p) => p.bowls && !xi.contains(p)).toList()
    ..sort((a, b) => b.bowlRating.compareTo(a.bowlRating));
  xi.addAll(bowlers.take(5));
  final rest = players.where((p) => !xi.contains(p)).toList()
    ..sort((a, b) => (b.batRating + b.bowlRating).compareTo(a.batRating + a.bowlRating));
  xi.addAll(rest.take(11 - xi.length));
  xi.sort((a, b) => v(b).compareTo(v(a)));
  if (xi.length < 11) throw StateError('not enough players for an XI (${xi.length})');
  return xi;
}

/// Checks a coach's own XI: 11 distinct players from the nation's squad, at least 5 who bowl.
String? validateXi(List<Player> xi, List<Player> squad) {
  if (xi.length != 11) return 'Pick exactly 11 players.';
  if (xi.map((p) => p.id).toSet().length != 11) return 'A player is picked twice.';
  if (!xi.every(squad.contains)) return 'Every player must be in the squad.';
  if (xi.where((p) => p.bowls).length < 5) return 'Pick at least 5 bowlers so the overs can be bowled.';
  return null;
}

/// Players in a tournament squad, as in ICC events.
const tournamentSquadSize = 15;

/// The computer's tournament squad from a nation's [pool]: its best XI, then the best of the rest,
/// with at least six who bowl when the pool has them, so an injury still leaves five bowlers.
List<Player> pickSquad(List<Player> pool, double wicketCost, {int size = tournamentSquadSize}) {
  if (pool.length <= size) return List.of(pool);
  final squad = pickXi(pool, wicketCost);
  double worth(Player p) => p.batValue(wicketCost) * 10 + p.bowlRating + p.batRating;
  final rest = pool.where((p) => !squad.contains(p)).toList()..sort((a, b) => worth(b).compareTo(worth(a)));
  if (squad.where((p) => p.bowls).length < 6) {
    final b = rest.where((p) => p.bowls).toList()..sort((a, b) => b.bowlRating.compareTo(a.bowlRating));
    if (b.isNotEmpty) {
      squad.add(b.first);
      rest.remove(b.first);
    }
  }
  squad.addAll(rest.take(size - squad.length));
  return squad;
}

/// Checks a tournament squad: exactly [size] distinct players from the nation's list, with at
/// least five who bowl so an XI can be picked.
String? validateSquad(List<Player> squad, List<Player> pool, {int size = tournamentSquadSize}) {
  if (squad.map((p) => p.id).toSet().length != squad.length) return 'A player is picked twice.';
  if (!squad.every(pool.contains)) return 'Every player must be from the nation\'s list.';
  if (squad.length != size) return 'Pick exactly $size players (now ${squad.length}).';
  if (squad.where((p) => p.bowls).length < 5) return 'Pick at least 5 bowlers, or no XI can bowl the overs.';
  return null;
}

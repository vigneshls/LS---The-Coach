/// Series and tournaments: fixtures, points tables, net run rate and knockouts.
///
/// Tournament names are original to this game. Formats use the engine names: 'T20I', 'ODI', 'Test'.
library;

import 'dart:math' as math;

import 'data.dart';
import 'franchise.dart';
import 'match.dart';

enum CompetitionKind { series, tournament }

/// A tournament the player can enter. [groups] splits the teams for the league stage; [rounds] is how
/// many times each pair meets there; [knockout] is 'final' or 'semis' (semi-finals, then a final).
class CompetitionDef {
  final String id, name, blurb;
  final List<String> formatOptions;
  final List<String> defaultTeams;
  final int minTeams, maxTeams, groups, rounds;
  final String knockout;
  const CompetitionDef(
    this.id,
    this.name,
    this.blurb,
    this.formatOptions,
    this.defaultTeams,
    this.minTeams,
    this.maxTeams, {
    this.groups = 1,
    this.rounds = 1,
    this.knockout = 'final',
  });
}

const List<CompetitionDef> tournaments = [
  CompetitionDef(
    'urn',
    'The Urn',
    'A five-Test series between two old rivals.',
    ['Test'],
    ['England', 'Australia'],
    2,
    2,
    knockout: 'none',
  ),
  CompetitionDef(
    'desert',
    'Desert Cup',
    'A desert one-day event: every side plays the others twice, then a final.',
    ['ODI'],
    ['India', 'Pakistan', 'Sri Lanka'],
    3,
    4,
    rounds: 2,
  ),
  CompetitionDef(
    'asian',
    'Asian Championship',
    'The Asian nations in a league, then a final.',
    ['T20I', 'ODI'],
    ['India', 'Pakistan', 'Sri Lanka', 'Bangladesh', 'Afghanistan'],
    4,
    6,
  ),
  CompetitionDef(
    'world50',
    'World 50-Over Cup',
    'Everyone plays everyone, then semi-finals and a final.',
    ['ODI'],
    [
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
    ],
    6,
    12,
    knockout: 'semis',
  ),
  CompetitionDef(
    'worldT20',
    'World T20 Cup',
    'Two groups, then semi-finals and a final.',
    ['T20I'],
    [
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
      'Ireland',
      'Zimbabwe',
    ],
    8,
    12,
    groups: 2,
    knockout: 'semis',
  ),
];

CompetitionDef? tournamentById(String id) {
  if (id == franchiseLeagueDef.id) return franchiseLeagueDef;
  for (final t in tournaments) {
    if (t.id == id) return t;
  }
  return null;
}

/// What a match left behind for the table: the winner, the result line and, per team,
/// (runs scored, balls faced for net run rate).
/// One player's numbers in one match, or added up over a competition.
class PlayerLine {
  final String id, name, team;
  int runs, balls, outs, innings, wickets, conceded, overs;
  PlayerLine(
    this.id,
    this.name,
    this.team, {
    this.runs = 0,
    this.balls = 0,
    this.outs = 0,
    this.innings = 0,
    this.wickets = 0,
    this.conceded = 0,
    this.overs = 0,
  });

  /// A plain measure of what the player did: runs, plus 25 a wicket, less runs given away beyond a
  /// run a ball. Picks the player of the match and of the series.
  double get impact => runs + 25.0 * wickets - math.max(0, conceded - overs * 6) * 0.5;

  String get summary =>
      [if (innings > 0) '$runs${outs < innings ? '*' : ''} ($balls)', if (overs > 0) '$wickets/$conceded'].join(', ');

  void add(PlayerLine o) {
    runs += o.runs;
    balls += o.balls;
    outs += o.outs;
    innings += o.innings;
    wickets += o.wickets;
    conceded += o.conceded;
    overs += o.overs;
  }

  List<Object> toJson() => [id, name, team, runs, balls, outs, innings, wickets, conceded, overs];

  factory PlayerLine.fromJson(List<dynamic> j) => PlayerLine(
    j[0] as String,
    j[1] as String,
    j[2] as String,
    runs: j[3] as int,
    balls: j[4] as int,
    outs: j[5] as int,
    innings: j[6] as int,
    wickets: j[7] as int,
    conceded: j[8] as int,
    overs: j[9] as int,
  );

  /// Every player's numbers in [m], super overs left out.
  static Map<String, PlayerLine> ofMatch(Match m) {
    final lines = <String, PlayerLine>{};
    for (final e in m.teams.entries) {
      for (final p in e.value) {
        lines[p.id] = PlayerLine(p.id, p.name, e.key);
      }
    }
    for (final inn in m.innings) {
      if (!m.rules.isTest && inn.number > 2) continue;
      for (final e in inn.batterBalls.entries) {
        final l = lines[e.key];
        if (l == null) continue;
        l.balls += e.value;
        l.runs += inn.batterRuns[e.key] ?? 0;
        l.innings++;
        if (inn.out.contains(e.key)) l.outs++;
      }
      for (final e in inn.bowlerOvers.entries) {
        final l = lines[e.key];
        if (l == null) continue;
        l.overs += e.value;
        l.wickets += inn.bowlerWkts[e.key] ?? 0;
        l.conceded += inn.bowlerRuns[e.key] ?? 0;
      }
    }
    return lines;
  }

  /// The player of the match: the biggest impact, the winners' players first when close.
  static PlayerLine? best(Iterable<PlayerLine> lines, String? winner) {
    PlayerLine? top;
    double score(PlayerLine l) => l.impact + (l.team == winner ? 15 : 0);
    for (final l in lines) {
      if (top == null || score(l) > score(top)) top = l;
    }
    return top;
  }
}

class FixtureResult {
  final String? winner;
  final String text;
  final Map<String, (int, int)> nrr;
  final String scores;

  /// Each player's numbers in the match (empty in saves from before they were kept).
  final Map<String, PlayerLine> players;

  /// The player of the match's id.
  final String? best;
  const FixtureResult(this.winner, this.text, this.nrr, this.scores, {this.players = const {}, this.best});

  /// Reads a finished match. An all-out side counts its full quota of overs, as in the rules for NRR.
  factory FixtureResult.of(Match m) {
    final nrr = <String, (int, int)>{};
    for (final inn in m.innings) {
      if (!m.rules.isTest && inn.number > 2) continue; // super overs do not count
      final quota = m.rules.isTest ? inn.legalBalls : m.oversFor(inn) * 6;
      final balls = m.allOut(inn) ? quota : inn.legalBalls;
      final old = nrr[inn.batting] ?? (0, 0);
      nrr[inn.batting] = (old.$1 + inn.runs, old.$2 + balls);
    }
    final scores = m.innings
        .map((i) => '${i.batting} ${i.runs}${m.allOut(i) ? '' : '/${i.wickets}'}${i.declared ? 'd' : ''}')
        .join(', ');
    final players = PlayerLine.ofMatch(m);
    return FixtureResult(
      m.winner,
      m.result,
      nrr,
      scores,
      players: players,
      best: PlayerLine.best(players.values, m.winner)?.id,
    );
  }

  Map<String, dynamic> toJson() => {
    'w': winner,
    't': text,
    's': scores,
    'n': {
      for (final e in nrr.entries) e.key: [e.value.$1, e.value.$2],
    },
    if (players.isNotEmpty) 'p': [for (final l in players.values) l.toJson()],
    if (best != null) 'b': best,
  };

  factory FixtureResult.fromJson(Map<String, dynamic> j) => FixtureResult(
    j['w'] as String?,
    j['t'] as String,
    {
      for (final e in (j['n'] as Map<String, dynamic>).entries)
        e.key: ((e.value as List)[0] as int, (e.value as List)[1] as int),
    },
    j['s'] as String,
    players: {for (final l in (j['p'] as List? ?? const [])) (l as List)[0] as String: PlayerLine.fromJson(l)},
    best: j['b'] as String?,
  );
}

class Fixture {
  final int id;
  String a, b;
  final String stage, group;
  final int seed;
  FixtureResult? result;
  Fixture(this.id, this.a, this.b, this.stage, this.group, this.seed, [this.result]);

  bool get played => result != null;
  bool involves(String t) => a == t || b == t;
  bool get knockout => group.isEmpty && stage != 'Series';

  Map<String, dynamic> toJson() => {
    'id': id,
    'a': a,
    'b': b,
    'st': stage,
    'g': group,
    'seed': seed,
    if (result != null) 'r': result!.toJson(),
  };

  factory Fixture.fromJson(Map<String, dynamic> j) => Fixture(
    j['id'] as int,
    j['a'] as String,
    j['b'] as String,
    j['st'] as String,
    j['g'] as String,
    j['seed'] as int,
    j['r'] == null ? null : FixtureResult.fromJson(j['r'] as Map<String, dynamic>),
  );
}

class Standing {
  final String team;
  int played = 0, won = 0, lost = 0, tiedOrNoResult = 0, points = 0;
  int runsFor = 0, ballsFaced = 0, runsAgainst = 0, ballsBowled = 0;
  Standing(this.team);
  double get nrr =>
      (ballsFaced == 0 ? 0 : 6 * runsFor / ballsFaced) - (ballsBowled == 0 ? 0 : 6 * runsAgainst / ballsBowled);
}

/// Makes a computer-v-computer match for fixtures the player is not in.
typedef MatchMaker = Match Function(String format, String a, String b, int seed);

class Competition {
  final CompetitionKind kind;
  final String name, format, you;
  final String? tournamentId;
  final List<String> teams;
  final List<Fixture> fixtures;
  final int seed;
  Competition._(this.kind, this.name, this.format, this.you, this.tournamentId, this.teams, this.fixtures, this.seed);

  CompetitionDef? get def => tournamentId == null ? null : tournamentById(tournamentId!);

  /// A bilateral series of [matches] (1 to 5) between [you] and [opponent].
  factory Competition.series(
    String format,
    String you,
    String opponent,
    int matches,
    int seed, {
    String? name,
    String? tournamentId,
  }) {
    if (matches < 1 || matches > 5) throw ArgumentError('a series has 1 to 5 matches');
    final label = {'T20I': 'T20', 'ODI': 'ODI', 'Test': 'Test'}[format]!;
    final fx = [
      for (var i = 0; i < matches; i++)
        Fixture(i, i.isEven ? you : opponent, i.isEven ? opponent : you, 'Series', '', seed * 31 + i),
    ];
    return Competition._(
      CompetitionKind.series,
      name ?? '$you v $opponent $label series',
      format,
      you,
      tournamentId,
      [you, opponent],
      fx,
      seed,
    );
  }

  /// A tournament from [tournaments]. The Urn becomes a 5-Test series.
  factory Competition.tournament(CompetitionDef d, String format, String you, List<String> teams, int seed) {
    if (!d.formatOptions.contains(format)) throw ArgumentError('format not offered');
    if (!teams.contains(you)) throw ArgumentError('your team must take part');
    if (teams.length < d.minTeams || teams.length > d.maxTeams) throw ArgumentError('wrong number of teams');
    if (d.knockout == 'none') {
      return Competition.series(
        format,
        you,
        teams.firstWhere((t) => t != you),
        5,
        seed,
        name: d.name,
        tournamentId: d.id,
      );
    }
    // groups: deal the teams out in order, so the first teams are seeds of different groups
    final groups = <String, List<String>>{};
    for (var i = 0; i < teams.length; i++) {
      final g = d.groups == 1 ? 'League' : 'Group ${String.fromCharCode(65 + i % d.groups)}';
      groups.putIfAbsent(g, () => []).add(teams[i]);
    }
    final fx = <Fixture>[];
    final rounds = <List<(String, String, String)>>[];
    groups.forEach((g, list) {
      for (var r = 0; r < d.rounds; r++) {
        final rr = _roundRobin(list);
        for (var k = 0; k < rr.length; k++) {
          while (rounds.length <= r * rr.length + k) {
            rounds.add([]);
          }
          for (final (x, y) in rr[k]) {
            rounds[r * rr.length + k].add(r.isEven ? (x, y, g) : (y, x, g));
          }
        }
      }
    });
    for (final round in rounds) {
      for (final (x, y, g) in round) {
        fx.add(Fixture(fx.length, x, y, g, g, seed * 31 + fx.length));
      }
    }
    if (d.knockout == 'semis') {
      fx.add(Fixture(fx.length, '', '', 'Semi-final 1', '', seed * 31 + fx.length));
      fx.add(Fixture(fx.length, '', '', 'Semi-final 2', '', seed * 31 + fx.length));
    }
    fx.add(Fixture(fx.length, '', '', 'Final', '', seed * 31 + fx.length));
    return Competition._(CompetitionKind.tournament, d.name, format, you, d.id, List.of(teams), fx, seed);
  }

  /// Circle method: rounds of pairings in which everyone plays everyone once.
  static List<List<(String, String)>> _roundRobin(List<String> teams) {
    final t = [...teams, if (teams.length.isOdd) ''];
    final n = t.length;
    final out = <List<(String, String)>>[];
    for (var r = 0; r < n - 1; r++) {
      final round = <(String, String)>[];
      for (var i = 0; i < n ~/ 2; i++) {
        final x = t[i], y = t[n - 1 - i];
        if (x.isNotEmpty && y.isNotEmpty) round.add(r.isEven ? (x, y) : (y, x));
      }
      out.add(round);
      t.insert(1, t.removeLast());
    }
    return out;
  }

  List<String> get groupNames => {
    for (final f in fixtures)
      if (f.group.isNotEmpty) f.group,
  }.toList()..sort();

  /// Points table for a group: 2 for a win, 1 for a tie or draw; then net run rate, then wins.
  List<Standing> table([String? group]) {
    final g = group ?? (groupNames.isEmpty ? '' : groupNames.first);
    final rows = <String, Standing>{};
    for (final f in fixtures.where((f) => f.group == g || (kind == CompetitionKind.series))) {
      for (final t in [f.a, f.b]) {
        if (t.isNotEmpty) rows.putIfAbsent(t, () => Standing(t));
      }
      final r = f.result;
      if (r == null) continue;
      for (final t in [f.a, f.b]) {
        final row = rows[t]!;
        final opp = t == f.a ? f.b : f.a;
        row.played++;
        if (r.winner == t) {
          row.won++;
          row.points += 2;
        } else if (r.winner == null) {
          row.tiedOrNoResult++;
          row.points += 1;
        } else {
          row.lost++;
        }
        final mine = r.nrr[t] ?? (0, 0), theirs = r.nrr[opp] ?? (0, 0);
        row.runsFor += mine.$1;
        row.ballsFaced += mine.$2;
        row.runsAgainst += theirs.$1;
        row.ballsBowled += theirs.$2;
      }
    }
    final list = rows.values.toList()
      ..sort((x, y) {
        if (x.points != y.points) return y.points.compareTo(x.points);
        if (x.nrr != y.nrr) return y.nrr.compareTo(x.nrr);
        return y.won.compareTo(x.won);
      });
    return list;
  }

  /// Fills in knockout teams once the stage before them is complete.
  void _fillKnockouts() {
    final league = fixtures.where((f) => f.group.isNotEmpty).toList();
    if (league.isEmpty || league.any((f) => !f.played)) return;
    final semis = fixtures.where((f) => f.stage.startsWith('Semi')).toList();
    final fin = fixtures.firstWhere((f) => f.stage == 'Final');
    if (semis.isNotEmpty) {
      if (semis[0].a.isEmpty) {
        final gs = groupNames;
        if (gs.length == 1) {
          final t = table(gs.first);
          _set(semis[0], t[0].team, t[3].team);
          _set(semis[1], t[1].team, t[2].team);
        } else {
          final a = table(gs[0]), b = table(gs[1]);
          _set(semis[0], a[0].team, b[1].team);
          _set(semis[1], b[0].team, a[1].team);
        }
      }
      if (fin.a.isEmpty && semis.every((s) => s.played)) {
        fin.a = knockoutWinner(semis[0]);
        fin.b = knockoutWinner(semis[1]);
      }
    } else if (fin.a.isEmpty) {
      final t = table(groupNames.first);
      _set(fin, t[0].team, t[1].team);
    }
  }

  static void _set(Fixture f, String a, String b) {
    f.a = a;
    f.b = b;
  }

  /// A knockout needs a winner: after a tie, the side placed higher in the league goes through.
  String knockoutWinner(Fixture f) {
    final w = f.result?.winner;
    if (w != null) return w;
    for (final g in groupNames) {
      final order = table(g).map((r) => r.team).toList();
      final ia = order.indexOf(f.a), ib = order.indexOf(f.b);
      if (ia >= 0 && ib >= 0) return ia <= ib ? f.a : f.b;
    }
    // teams from different groups: the better league record
    Standing? rowOf(String t) {
      for (final g in groupNames) {
        for (final r in table(g)) {
          if (r.team == t) return r;
        }
      }
      return null;
    }

    final ra = rowOf(f.a), rb = rowOf(f.b);
    if (ra == null || rb == null) return f.a;
    if (ra.points != rb.points) return ra.points > rb.points ? f.a : f.b;
    return ra.nrr >= rb.nrr ? f.a : f.b;
  }

  /// The next fixture still to play, in order, or null when the competition is over.
  Fixture? get next {
    _fillKnockouts();
    for (final f in fixtures) {
      if (!f.played) return f.a.isEmpty ? null : f;
    }
    return null;
  }

  bool get finished => next == null && fixtures.every((f) => f.played || f.a.isEmpty);

  /// Every player's numbers added up over the matches played so far.
  Map<String, PlayerLine> get playerTotals {
    final t = <String, PlayerLine>{};
    for (final f in fixtures) {
      for (final l in f.result?.players.values ?? const <PlayerLine>[]) {
        t.putIfAbsent(l.id, () => PlayerLine(l.id, l.name, l.team)).add(l);
      }
    }
    return t;
  }

  /// The top [n] run-scorers and wicket-takers so far.
  (List<PlayerLine>, List<PlayerLine>) leaders([int n = 5]) {
    final all = playerTotals.values;
    final runs = all.where((l) => l.runs > 0).toList()
      ..sort((a, b) => b.runs != a.runs ? b.runs.compareTo(a.runs) : a.balls.compareTo(b.balls));
    final wkts = all.where((l) => l.wickets > 0).toList()
      ..sort((a, b) => b.wickets != a.wickets ? b.wickets.compareTo(a.wickets) : a.conceded.compareTo(b.conceded));
    return (runs.take(n).toList(), wkts.take(n).toList());
  }

  /// Player of the series or tournament, once it is over: the biggest impact across it.
  PlayerLine? get playerOfSeries => finished ? PlayerLine.best(playerTotals.values, null) : null;

  /// Player of the match awards so far, by player id.
  Map<String, int> get awards {
    final a = <String, int>{};
    for (final f in fixtures) {
      final b = f.result?.best;
      if (b != null) a[b] = (a[b] ?? 0) + 1;
    }
    return a;
  }

  /// True when the player's side can no longer play (out of a tournament before the end).
  bool get youAreOut =>
      kind == CompetitionKind.tournament && !fixtures.any((f) => !f.played && (f.involves(you) || f.a.isEmpty));

  void record(Fixture f, FixtureResult r) {
    f.result = r;
    _fillKnockouts();
  }

  /// Plays every computer-v-computer fixture up to the player's next match (or to the end).
  /// Returns the player's next fixture, or null.
  /// [played] sees each finished match first (fitness and form for the computer sides).
  Fixture? simulateToYourMatch(MatchMaker make, {void Function(Match m)? played}) {
    while (true) {
      final f = next;
      if (f == null) return null;
      if (f.involves(you)) return f;
      final m = make(format, f.a, f.b, f.seed).playAll();
      played?.call(m);
      record(f, FixtureResult.of(m));
    }
  }

  /// Champion of a finished tournament, or the series line ("England win 3-1", "Series drawn 2-2").
  String? get outcome {
    if (!finished) return null;
    if (kind == CompetitionKind.series) {
      final a = teams[0], b = teams[1];
      final wa = fixtures.where((f) => f.result?.winner == a).length;
      final wb = fixtures.where((f) => f.result?.winner == b).length;
      if (wa == wb) return 'Series drawn $wa-$wb';
      return wa > wb ? '$a win the series $wa-$wb' : '$b win the series $wb-$wa';
    }
    final fin = fixtures.firstWhere((f) => f.stage == 'Final');
    return '${knockoutWinner(fin)} win the $name';
  }

  /// Series score line while it is under way, such as "India lead 2-1".
  String get seriesLine {
    final a = teams[0], b = teams[1];
    final wa = fixtures.where((f) => f.result?.winner == a).length;
    final wb = fixtures.where((f) => f.result?.winner == b).length;
    if (wa == wb) return 'Level ${math.max(wa, wb)}-${math.min(wa, wb)}';
    return wa > wb ? '$a lead $wa-$wb' : '$b lead $wb-$wa';
  }

  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    'name': name,
    'format': format,
    'you': you,
    'tid': tournamentId,
    'teams': teams,
    'seed': seed,
    'fixtures': [for (final f in fixtures) f.toJson()],
  };

  factory Competition.fromJson(Map<String, dynamic> j) {
    final c = Competition._(
      CompetitionKind.values.byName(j['kind'] as String),
      j['name'] as String,
      j['format'] as String,
      j['you'] as String,
      j['tid'] as String?,
      List<String>.from(j['teams'] as List),
      [for (final f in j['fixtures'] as List) Fixture.fromJson(f as Map<String, dynamic>)],
      j['seed'] as int,
    );
    c._fillKnockouts();
    return c;
  }
}

/// Plain format names for the screens.
const Map<String, String> formatNames = {'T20I': 'T20', 'ODI': 'ODI', 'Test': 'Test'};

/// Every nation the game knows, for pickers.
List<String> get allNations => nations;

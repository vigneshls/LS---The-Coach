import 'dart:convert';

import 'package:cricket_engine/cricket_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'game_data.dart';
import 'match_controller.dart';
import 'profile.dart';

/// What you are playing now: a quick match, or a series or tournament with maybe a match under way.
/// The whole of it saves as one JSON document (see [toJson]).
class GameSession {
  GameSession(this.data, {this.comp, this.franchise});
  final GameData data;
  Competition? comp;

  /// A franchise season: its auction squads stand in for the nations' squads.
  FranchiseSeason? franchise;

  /// Form and injuries across this series, tournament or season.
  FitnessBook fitness = FitnessBook();

  /// How players developed when the last season ended, for the competition screen.
  List<String> seasonNews = [];

  /// The fixture the current match is for, inside [comp].
  int? fixtureId;
  MatchController? match;

  Fixture? get fixture => comp == null || fixtureId == null ? null : comp!.fixtures[fixtureId!];

  /// The 15-player squads named before a series or tournament, by team: player ids. Empty for a
  /// quick match, a franchise season and saves from before squads were named.
  final Map<String, List<String>> squads = {};

  /// Replacements made during this series or tournament, newest last: who came in for whom.
  final List<({String team, String out, String into})> replacements = [];

  /// A nation's whole list of players for [format]: where squads are picked and replacements come from.
  List<Player> poolFor(String format, String team) => data.squads(format).byNation[team] ?? const [];

  /// A team's squad: the franchise's from the auction, the squad named for this series or
  /// tournament, or else the nation's whole list.
  List<Player> squadFor(String format, String team) {
    final f = franchise?.squad(team);
    if (f != null) return f;
    final pool = poolFor(format, team);
    final ids = squads[team];
    if (ids == null) return pool;
    final byId = {for (final p in pool) p.id: p};
    return [for (final id in ids) ?byId[id]];
  }

  /// Names every team's squad for the competition: yours as you picked it, the others by the computer.
  void nameSquads(List<Player> yours) {
    final k = comp;
    if (k == null) return;
    final w = formats[k.format]!.wicketCost;
    squads
      ..clear()
      ..[k.you] = [for (final p in yours) p.id];
    for (final t in k.teams) {
      if (t != k.you) squads[t] = [for (final p in pickSquad(poolFor(k.format, t), w)) p.id];
    }
    autosave();
  }

  /// Players who could come in for [team]: the nation's list outside its squad, fit to play.
  List<Player> replacementsFor(String format, String team) {
    final inSquad = squads[team]?.toSet() ?? const <String>{};
    return [
      for (final p in poolFor(format, team))
        if (!inSquad.contains(p.id) && fitness.available(p.id)) p,
    ];
  }

  /// Replaces [out] in [team]'s squad with [into] from outside it, as an injury replacement: [out]
  /// cannot come back into this squad.
  void replace(String team, String out, String into) {
    final ids = squads[team];
    if (ids == null || !ids.contains(out) || ids.contains(into)) return;
    ids[ids.indexOf(out)] = into;
    replacements.add((team: team, out: out, into: into));
    autosave();
  }

  /// The computer's sides replace an injured player only when they could not otherwise name an XI
  /// with five bowlers.
  void computerReplacements() {
    final k = comp;
    if (k == null || squads.isEmpty) return;
    for (final t in k.teams) {
      if (t == k.you || squads[t] == null) continue;
      for (var guard = 0; guard < 4; guard++) {
        final fit = squadFor(k.format, t).where((p) => fitness.available(p.id)).toList();
        if (fit.length >= 11 && fit.where((p) => p.bowls).length >= 5) break;
        final hurt = squadFor(k.format, t).where((p) => !fitness.available(p.id)).toList();
        final options = replacementsFor(k.format, t);
        if (hurt.isEmpty || options.isEmpty) break;
        final needBowler = fit.where((p) => p.bowls).length < 5;
        final out = hurt.firstWhere((p) => p.bowls == needBowler, orElse: () => hurt.first);
        options.sort((a, b) => needBowler ? b.bowlRating.compareTo(a.bowlRating) : b.batRating.compareTo(a.batRating));
        replace(t, out.id, options.first.id);
      }
    }
  }

  /// The squad without players injured in an earlier match of this competition.
  List<Player> availableFor(String format, String team) {
    final all = squadFor(format, team);
    final fit = all.where((p) => fitness.available(p.id)).toList();
    return fit.where((p) => p.bowls).length >= 5 && fit.length >= 11 ? fit : all;
  }

  /// The XI the pick screen opens with: your last XI for this team and format, in the same batting
  /// order, with anyone injured or no longer in the squad swapped for the best fit from the rest
  /// (a bowler for a bowler). The computer's best XI when you have not picked one yet.
  List<Player> startingXi(String format, String team) {
    final avail = availableFor(format, team);
    final best = pickXi(avail, formats[format]!.wicketCost);
    final kept = data.profile.lastXi[Profile.xiKey(format, team)];
    if (kept == null || kept.length != 11) return best;
    final byId = {for (final p in avail) p.id: p};
    final everyone = {for (final p in data.squads(format).byNation[team] ?? const <Player>[]) p.id: p};
    for (final p in squadFor(format, team)) {
      everyone[p.id] = p;
    }
    final xi = <Player?>[for (final id in kept) byId[id]];
    final spare = [...best, ...avail].where((p) => !xi.contains(p)).toSet().toList();
    for (var i = 0; i < xi.length; i++) {
      if (xi[i] != null || spare.isEmpty) continue;
      final gone = everyone[kept[i]];
      final fit = spare.firstWhere((p) => gone == null || p.bowls == gone.bowls, orElse: () => spare.first);
      xi[i] = fit;
      spare.remove(fit);
    }
    final picked = xi.whereType<Player>().toList();
    return validateXi(picked, squadFor(format, team)) == null ? picked : best;
  }

  /// Builds a computer-v-computer match for the fixtures you are not in.
  Match makeMatch(String format, String a, String b, int seed) {
    final w = formats[format]!.wicketCost;
    final xa = pickXi(availableFor(format, a), w), xb = pickXi(availableFor(format, b), w);
    // the same rules as your own matches: weather, toss, super over, tiring bowlers, form and captains
    return Match(
      format,
      a,
      xa,
      b,
      xb,
      data.model(format),
      seed: seed,
      setup: MatchSetup.full.copyWith(
        form: {
          for (final p in [...xa, ...xb])
            if ((fitness.form[p.id] ?? 1) != 1) p.id: fitness.form[p.id]!,
        },
        leadership: {a: leadershipBonus(defaultCaptain(xa)), b: leadershipBonus(defaultCaptain(xb))},
      ),
    );
  }

  /// Fitness and form after a match: only the two squads in it heal or cool off.
  void _afterMatch(String format, Match m) {
    final ids = {
      for (final t in m.teams.keys)
        for (final p in squadFor(format, t)) p.id,
      for (final xi in m.teams.values)
        for (final p in xi) p.id,
    };
    fitness.afterMatch(m, squads: ids);
  }

  /// Plays every fixture left (after you are knocked out), with fitness and form as usual.
  void playOutRest() {
    final k = comp;
    if (k == null) return;
    while (k.next != null) {
      final f = k.next!;
      final m = makeMatch(k.format, f.a, f.b, f.seed).playAll();
      _afterMatch(k.format, m);
      k.record(f, FixtureResult.of(m));
      computerReplacements();
    }
  }

  /// Plays the computer fixtures up to your next match, with injuries and form for every side.
  Fixture? playToYourMatch() {
    final k = comp;
    if (k == null) return null;
    final f = k.simulateToYourMatch(makeMatch, played: (m) => _afterMatch(k.format, m));
    computerReplacements();
    return f;
  }

  /// The extra rules for your match: weather, toss, super over, fitness, form, captains and difficulty.
  MatchSetup setupFor(String you, List<Player> xi, String opponent, List<Player> their, String? captainId) {
    final capt = xi.where((p) => p.id == captainId).firstOrNull ?? defaultCaptain(xi);
    final d = data.profile.difficulty;
    return MatchSetup.full.copyWith(
      form: {
        for (final p in [...xi, ...their])
          if ((fitness.form[p.id] ?? 1) != 1) p.id: fitness.form[p.id]!,
      },
      leadership: {you: leadershipBonus(capt), opponent: leadershipBonus(defaultCaptain(their))},
      edge: switch (d) {
        Difficulty.easy => {opponent: -difficultyEdge},
        Difficulty.hard => {opponent: difficultyEdge},
        Difficulty.normal => const {},
      },
    );
  }

  /// Starts your match with your XI. In a series or tournament the fixture's seed is used.
  MatchController startMatch(
    String format,
    String you,
    List<Player> xi,
    String opponent, {
    int? seed,
    String? captainId,
  }) {
    // the next match's pick screen opens with this XI
    data.profile.lastXi[Profile.xiKey(format, you)] = [for (final p in xi) p.id];
    data.profile.save();
    final their = pickXi(availableFor(format, opponent), formats[format]!.wicketCost);
    final f = fixture;
    final setup = setupFor(you, xi, opponent, their, captainId);
    final d = data.profile.difficulty;
    final c = MatchController.fresh(
      format,
      you,
      xi,
      opponent,
      their,
      data.model(format),
      seed: seed ?? f?.seed,
      setup: setup,
      difficulty: d,
      captainId: captainId,
    );
    match = c;
    c.onProgress = autosave;
    autosave();
    return c;
  }

  /// Records your finished match in the competition and plays on to your next one.
  void recordMatch() {
    final c = match, f = fixture, k = comp;
    if (c == null || !c.finished) return;
    final profile = data.profile;
    profile.career.addMatch(c.match);
    profile.development.noteAppearances(c.yourXi.map((p) => p.id));
    if (k != null && f != null) {
      _afterMatch(k.format, c.match);
      k.record(f, FixtureResult.of(c.match));
      computerReplacements();
      fixtureId = null;
    }
    match = null;
    profile.save();
    autosave();
  }

  /// Ends the season once the competition is over: players develop, for every competition after it.
  void endSeasonIfDone() {
    final k = comp;
    if (k == null || !k.finished || seasonNews.isNotEmpty) return;
    final raw = {
      for (final s in data.rawSquads(k.format).byNation.values)
        for (final p in s) p.id: p,
    };
    final players = <Player>[];
    for (final t in k.teams) {
      for (final p in squadFor(k.format, t)) {
        final r = raw[p.id];
        if (r != null) players.add(r);
      }
    }
    final season = data.profile.development.season;
    final lines = data.profile.development.endSeason(players);
    seasonNews = ['Season $season is over. Players develop with experience:', ...lines];
    data.refresh();
    data.profile.save();
    autosave();
  }

  /// Lets the computer coach play your next fixture as well.
  void simulateYourMatch() {
    final k = comp;
    if (k == null) return;
    final f = playToYourMatch();
    if (f == null) return;
    final m = makeMatch(k.format, f.a, f.b, f.seed).playAll();
    // your auto-played match counts in your records and career stats, as a coached one does
    data.profile.career.addMatch(m);
    data.profile.development.noteAppearances(m.teams[k.you]!.map((p) => p.id));
    data.profile.save();
    _afterMatch(k.format, m);
    k.record(f, FixtureResult.of(m));
    computerReplacements();
    autosave();
  }

  /// Short line for the save list.
  String get summary {
    final c = match;
    final k = comp;
    final parts = <String>[];
    if (k != null) parts.add(k.name);
    if (k == null && franchise != null) parts.add('Franchise auction: ${franchise!.you}');
    if (c != null) {
      final inn = c.inn;
      parts.add('${c.you} v ${c.opponent} ${formatNames[c.format]}');
      parts.add(c.finished ? c.match.result : '${inn.batting} ${inn.runs}/${inn.wickets} (${inn.overText} ov)');
    } else if (k != null) {
      parts.add(k.finished ? (k.outcome ?? 'Finished') : 'Between matches');
    }
    return parts.join(' · ');
  }

  bool get isEmpty => comp == null && match == null && franchise == null;

  Map<String, dynamic> toJson() => {
    'v': 1,
    if (comp != null) 'comp': comp!.toJson(),
    if (franchise != null) 'fr': franchise!.toJson(),
    'fit': fitness.toJson(),
    if (seasonNews.isNotEmpty) 'sn': seasonNews,
    if (fixtureId != null) 'fx': fixtureId,
    if (squads.isNotEmpty) 'sq': squads,
    if (replacements.isNotEmpty)
      'rp': [
        for (final r in replacements) [r.team, r.out, r.into],
      ],
    if (match != null) 'match': match!.toJson(),
  };

  static GameSession fromJson(Map<String, dynamic> j, GameData data) {
    final s = GameSession(
      data,
      comp: j['comp'] == null ? null : Competition.fromJson(j['comp'] as Map<String, dynamic>),
    );
    s.fixtureId = j['fx'] as int?;
    final fr = j['fr'] as Map<String, dynamic>?;
    if (fr != null) {
      final byId = {for (final p in data.allPlayers('T20I')) p.id: p};
      s.franchise = FranchiseSeason.fromJson(fr, byId);
    }
    // the league inside the franchise season is the same competition as [comp]
    if (s.franchise?.league != null && s.comp != null) s.franchise!.league = s.comp;
    if (j['fit'] != null) s.fitness = FitnessBook.fromJson(j['fit'] as Map<String, dynamic>);
    s.seasonNews = List<String>.from(j['sn'] as List? ?? const []);
    for (final e in (j['sq'] as Map<String, dynamic>? ?? const {}).entries) {
      s.squads[e.key] = List<String>.from(e.value as List);
    }
    for (final r in (j['rp'] as List? ?? const [])) {
      final l = List<String>.from(r as List);
      s.replacements.add((team: l[0], out: l[1], into: l[2]));
    }
    final m = j['match'] as Map<String, dynamic>?;
    if (m != null) {
      final fmt = m['format'] as String;
      s.match = MatchController.fromJson(m, data.squads(fmt), data.model(fmt))..onProgress = s.autosave;
    }
    return s;
  }

  void autosave() => SaveStore.write(SaveStore.autoKey, this, 'Auto-save');
}

class SaveInfo {
  final String key, name, summary;
  final DateTime saved;
  const SaveInfo(this.key, this.name, this.summary, this.saved);
}

/// The auto-save and three named slots, kept with shared_preferences on the phone.
class SaveStore {
  static const autoKey = 'save_auto';
  static const slotKeys = ['save_1', 'save_2', 'save_3'];

  static Future<void> write(String key, GameSession s, String name) async {
    final prefs = await SharedPreferences.getInstance();
    if (s.isEmpty) {
      await prefs.remove(key);
      return;
    }
    final doc = {'name': name, 'summary': s.summary, 'saved': DateTime.now().toIso8601String(), 'game': s.toJson()};
    await prefs.setString(key, jsonEncode(doc));
  }

  static Future<SaveInfo?> info(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);
    if (raw == null) return null;
    try {
      final d = jsonDecode(raw) as Map<String, dynamic>;
      return SaveInfo(key, d['name'] as String, d['summary'] as String, DateTime.parse(d['saved'] as String));
    } catch (_) {
      return null;
    }
  }

  static Future<GameSession?> load(String key, GameData data) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);
    if (raw == null) return null;
    final d = jsonDecode(raw) as Map<String, dynamic>;
    return GameSession.fromJson(d['game'] as Map<String, dynamic>, data);
  }

  static Future<void> clear(String key) async => (await SharedPreferences.getInstance()).remove(key);
}

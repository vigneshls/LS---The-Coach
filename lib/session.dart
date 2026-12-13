import 'dart:convert';

import 'package:cricket_engine/cricket_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'game_data.dart';
import 'match_controller.dart';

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

  /// A team's squad: the nation's, or the franchise's from the auction.
  List<Player> squadFor(String format, String team) =>
      franchise?.squad(team) ?? data.squads(format).byNation[team] ?? const [];

  /// The squad without players injured in an earlier match of this competition.
  List<Player> availableFor(String format, String team) {
    final all = squadFor(format, team);
    final fit = all.where((p) => fitness.available(p.id)).toList();
    return fit.where((p) => p.bowls).length >= 5 && fit.length >= 11 ? fit : all;
  }

  /// Builds a computer-v-computer match for the fixtures you are not in.
  Match makeMatch(String format, String a, String b, int seed) {
    final w = formats[format]!.wicketCost;
    return Match(
      format,
      a,
      pickXi(availableFor(format, a), w),
      b,
      pickXi(availableFor(format, b), w),
      data.model(format),
      seed: seed,
    );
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
      fitness.afterMatch(c.match);
      k.record(f, FixtureResult.of(c.match));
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
    final f = k.simulateToYourMatch(makeMatch);
    if (f == null) return;
    final m = makeMatch(k.format, f.a, f.b, f.seed).playAll();
    fitness.afterMatch(m);
    k.record(f, FixtureResult.of(m));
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

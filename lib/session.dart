import 'dart:convert';

import 'package:cricket_engine/cricket_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'game_data.dart';
import 'match_controller.dart';

/// What you are playing now: a quick match, or a series or tournament with maybe a match under way.
/// The whole of it saves as one JSON document (see [toJson]).
class GameSession {
  GameSession(this.data, {this.comp});
  final GameData data;
  Competition? comp;

  /// The fixture the current match is for, inside [comp].
  int? fixtureId;
  MatchController? match;

  Fixture? get fixture => comp == null || fixtureId == null ? null : comp!.fixtures[fixtureId!];

  /// Builds a computer-v-computer match for the fixtures you are not in.
  Match makeMatch(String format, String a, String b, int seed) {
    final s = data.squads(format);
    final w = formats[format]!.wicketCost;
    return Match(format, a, pickXi(s.byNation[a]!, w), b, pickXi(s.byNation[b]!, w), data.model(format), seed: seed);
  }

  /// Starts your match with your XI. In a series or tournament the fixture's seed is used.
  MatchController startMatch(String format, String you, List<Player> xi, String opponent, {int? seed}) {
    final their = pickXi(data.squads(format).byNation[opponent]!, formats[format]!.wicketCost);
    final f = fixture;
    final c = seed != null || f != null
        ? MatchController(format, you, xi, opponent, their, data.model(format), seed: seed ?? f!.seed)
        : MatchController.fresh(format, you, xi, opponent, their, data.model(format));
    match = c;
    c.onProgress = autosave;
    autosave();
    return c;
  }

  /// Records your finished match in the competition and plays on to your next one.
  void recordMatch() {
    final c = match, f = fixture, k = comp;
    if (c == null || !c.finished) return;
    if (k != null && f != null) {
      k.record(f, FixtureResult.of(c.match));
      fixtureId = null;
    }
    match = null;
    autosave();
  }

  /// Lets the computer coach play your next fixture as well.
  void simulateYourMatch() {
    final k = comp;
    if (k == null) return;
    final f = k.simulateToYourMatch(makeMatch);
    if (f == null) return;
    k.record(f, FixtureResult.of(makeMatch(k.format, f.a, f.b, f.seed).playAll()));
    autosave();
  }

  /// Short line for the save list.
  String get summary {
    final c = match;
    final k = comp;
    final parts = <String>[];
    if (k != null) parts.add(k.name);
    if (c != null) {
      final inn = c.inn;
      parts.add('${c.you} v ${c.opponent} ${formatNames[c.format]}');
      parts.add(c.finished ? c.match.result : '${inn.batting} ${inn.runs}/${inn.wickets} (${inn.overText} ov)');
    } else if (k != null) {
      parts.add(k.finished ? (k.outcome ?? 'Finished') : 'Between matches');
    }
    return parts.join(' · ');
  }

  bool get isEmpty => comp == null && match == null;

  Map<String, dynamic> toJson() => {
    'v': 1,
    if (comp != null) 'comp': comp!.toJson(),
    if (fixtureId != null) 'fx': fixtureId,
    if (match != null) 'match': match!.toJson(),
  };

  static GameSession fromJson(Map<String, dynamic> j, GameData data) {
    final s = GameSession(
      data,
      comp: j['comp'] == null ? null : Competition.fromJson(j['comp'] as Map<String, dynamic>),
    );
    s.fixtureId = j['fx'] as int?;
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

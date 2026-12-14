import 'dart:convert';

import 'package:cricket_engine/cricket_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A change you made to a player in the editor: a new name, and batting and bowling made better
/// (above 1) or worse (below 1).
class PlayerEdit {
  final String? name;
  final double bat, bowl;
  const PlayerEdit({this.name, this.bat = 1, this.bowl = 1});

  bool get isEmpty => (name == null || name!.trim().isEmpty) && bat == 1 && bowl == 1;

  Map<String, dynamic> toJson() => {if (name != null) 'n': name, 'b': bat, 'w': bowl};
  factory PlayerEdit.fromJson(Map<String, dynamic> j) =>
      PlayerEdit(name: j['n'] as String?, bat: (j['b'] as num).toDouble(), bowl: (j['w'] as num).toDouble());
}

/// Everything that lasts beyond one game: the difficulty, career stats and records, how players
/// have developed over seasons, your captains, the editor's changes and kits, and the tutorial.
class Profile {
  Difficulty difficulty = Difficulty.normal;
  CareerBook career = CareerBook();
  Development development = Development();
  final Map<String, PlayerEdit> edits = {};

  /// Team name to (shirt, trim) colours, as ARGB integers.
  final Map<String, (int, int)> kits = {};
  bool tutorialDone = false;

  /// Your last Playing XI for each team and format ('T20I|India'): player ids in batting order.
  final Map<String, List<String>> lastXi = {};

  static String xiKey(String format, String team) => '$format|$team';

  static const key = 'profile';

  /// Applies your edits, then development, to a player from the pack.
  Player apply(Player p) {
    final e = edits[p.id];
    final edited = e == null
        ? p
        : p.adjusted(name: (e.name?.trim().isEmpty ?? true) ? null : e.name, bat: e.bat, bowl: e.bowl);
    return development.apply(edited);
  }

  /// Your captain for [team], if you picked one.
  String? captainOf(String team) => development.captains[team];

  Map<String, dynamic> toJson() => {
    'd': difficulty.name,
    'c': career.toJson(),
    'dev': development.toJson(),
    'e': {for (final e in edits.entries) e.key: e.value.toJson()},
    'k': {
      for (final e in kits.entries) e.key: [e.value.$1, e.value.$2],
    },
    't': tutorialDone,
    'x': lastXi,
  };

  static Profile fromJson(Map<String, dynamic> j) {
    final p = Profile()
      ..difficulty = Difficulty.values.asNameMap()[j['d']] ?? Difficulty.normal
      ..career = CareerBook.fromJson((j['c'] as Map<String, dynamic>?) ?? const {})
      ..development = Development.fromJson((j['dev'] as Map<String, dynamic>?) ?? const {})
      ..tutorialDone = j['t'] == true;
    (j['e'] as Map? ?? const {}).forEach(
      (k, v) => p.edits[k as String] = PlayerEdit.fromJson((v as Map).cast<String, dynamic>()),
    );
    (j['x'] as Map? ?? const {}).forEach((k, v) => p.lastXi[k as String] = (v as List).cast<String>());
    (j['k'] as Map? ?? const {}).forEach((k, v) {
      final l = v as List;
      p.kits[k as String] = (l[0] as int, l[1] as int);
    });
    return p;
  }

  static Future<Profile> load() async {
    final raw = (await SharedPreferences.getInstance()).getString(key);
    if (raw == null) return Profile();
    try {
      return fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return Profile();
    }
  }

  Future<void> save() async => (await SharedPreferences.getInstance()).setString(key, jsonEncode(toJson()));
}

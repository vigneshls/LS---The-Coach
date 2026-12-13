import 'dart:convert';

import 'package:cricket_engine/cricket_engine.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'profile.dart';
import 'view/scene.dart' show kitOverrides;

/// Player pack and engine numbers, loaded once from the bundled assets, and your [profile].
class GameData {
  final Map<String, dynamic> pack, baseRates, calibration;
  final Map<String, Squads> _raw = {};
  final Map<String, Squads> _squads = {};
  final Map<String, BallModel> _models = {};
  Profile profile;
  GameData(this.pack, this.baseRates, this.calibration, {Profile? profile}) : profile = profile ?? Profile() {
    syncKits();
  }

  /// Puts the editor's kits into the ground view.
  void syncKits() {
    kitOverrides
      ..clear()
      ..addAll(profile.kits);
  }

  static Future<GameData> load() async {
    Future<Map<String, dynamic>> j(String name) async =>
        jsonDecode(await rootBundle.loadString('packages/cricket_engine/assets/$name')) as Map<String, dynamic>;
    return GameData(
      await j('player_pack.json'),
      await j('base_rates.json'),
      await j('calibration.json'),
      profile: await Profile.load(),
    );
  }

  String get packVersion => pack['version'] as String;

  /// The squads as the pack has them, before your edits and development.
  Squads rawSquads(String format) => _raw.putIfAbsent(format, () => loadSquads(format, pack));

  /// The squads you play with: the pack's players with your edits and their development.
  Squads squads(String format) => _squads.putIfAbsent(format, () {
    final raw = rawSquads(format);
    return Squads({
      for (final e in raw.byNation.entries) e.key: [for (final p in e.value) profile.apply(p)],
    }, raw.means);
  });

  /// Every player in [format], as you play with them.
  List<Player> allPlayers(String format) => [for (final s in squads(format).byNation.values) ...s];

  /// Call after the editor or a season changes players.
  void refresh() {
    _squads.clear();
    syncKits();
  }

  BallModel model(String format) =>
      _models.putIfAbsent(format, () => BallModel(format, rawSquads(format).means, baseRates, calibration));
}

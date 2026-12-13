import 'dart:convert';

import 'package:cricket_engine/cricket_engine.dart';
import 'package:flutter/services.dart' show rootBundle;

/// Player pack and engine numbers, loaded once from the bundled assets.
class GameData {
  final Map<String, dynamic> pack, baseRates, calibration;
  final Map<String, Squads> _squads = {};
  final Map<String, BallModel> _models = {};
  GameData(this.pack, this.baseRates, this.calibration);

  static Future<GameData> load() async {
    Future<Map<String, dynamic>> j(String name) async =>
        jsonDecode(await rootBundle.loadString('packages/cricket_engine/assets/$name')) as Map<String, dynamic>;
    return GameData(await j('player_pack.json'), await j('base_rates.json'), await j('calibration.json'));
  }

  String get packVersion => pack['version'] as String;

  Squads squads(String format) => _squads.putIfAbsent(format, () => loadSquads(format, pack));

  BallModel model(String format) =>
      _models.putIfAbsent(format, () => BallModel(format, squads(format).means, baseRates, calibration));
}

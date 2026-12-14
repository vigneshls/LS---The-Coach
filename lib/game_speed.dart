import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// How fast the match animation plays: 1x, 2x or 4x. Kept between runs.
abstract final class GameSpeed {
  static const steps = [1, 2, 4];
  static const _key = 'game_speed';

  static final ValueNotifier<int> value = ValueNotifier(1);

  static String label(int s) => '${s}x';

  static Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final s = p.getInt(_key) ?? 1;
      value.value = steps.contains(s) ? s : 1;
    } catch (_) {}
  }

  /// 1x, then 2x, then 4x, then back to 1x.
  static void next() => set(steps[(steps.indexOf(value.value) + 1) % steps.length]);

  static void set(int s) {
    if (!steps.contains(s) || s == value.value) return;
    value.value = s;
    SharedPreferences.getInstance().then((p) => p.setInt(_key, s)).catchError((Object _) => false);
  }
}

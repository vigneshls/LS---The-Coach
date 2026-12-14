import 'package:material_ui/material_ui.dart';

import 'game_data.dart';
import 'game_speed.dart';
import 'screens/home.dart';
import 'sfx.dart';
import 'view/depth.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized(); // audio needs Flutter ready before the first player
  Sfx.instance = AudioSfx();
  Sfx.loadMuted();
  GameSpeed.load();
  runApp(const CoachApp());
}

/// LS the coach.
class CoachApp extends StatelessWidget {
  const CoachApp({super.key, this.data});

  /// Tests pass data in; the app loads it from its assets.
  final GameData? data;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'LS the coach',
      debugShowCheckedModeBanner: false,
      theme: appTheme(),
      home: data != null
          ? HomeScreen(data: data!)
          : FutureBuilder<GameData>(
              future: GameData.load(),
              builder: (context, snap) {
                if (snap.hasError) {
                  return Scaffold(body: Center(child: Text('Could not load player data: ${snap.error}')));
                }
                if (!snap.hasData) return const Scaffold(body: Center(child: CircularProgressIndicator()));
                return HomeScreen(data: snap.data!);
              },
            ),
    );
  }
}

import 'package:audioplayers/audioplayers.dart';

/// Sounds the match view plays. All are original, synthesized by tools/make_sfx.py.
enum Cue { bat, stumps, cheer, bigCheer }

/// Plays match sounds. The app sets [instance] to [AudioSfx] at start; tests keep the silent one.
abstract class Sfx {
  static Sfx instance = const NoSfx();
  void play(Cue cue);
}

class NoSfx implements Sfx {
  const NoSfx();
  @override
  void play(Cue cue) {}
}

class AudioSfx implements Sfx {
  AudioSfx() {
    for (final c in Cue.values) {
      _players[c] = [for (var i = 0; i < 2; i++) AudioPlayer()..setReleaseMode(ReleaseMode.stop)];
    }
  }

  static const _files = {
    Cue.bat: 'sfx/bat.wav',
    Cue.stumps: 'sfx/stumps.wav',
    Cue.cheer: 'sfx/cheer.wav',
    Cue.bigCheer: 'sfx/cheer_big.wav',
  };
  final Map<Cue, List<AudioPlayer>> _players = {};
  final Map<Cue, int> _next = {};

  @override
  void play(Cue cue) {
    final list = _players[cue]!;
    final i = (_next[cue] ?? 0) % list.length;
    _next[cue] = i + 1;
    final p = list[i];
    // sounds are a nice-to-have: never let a failed play break the match
    p.stop().then((_) => p.play(AssetSource(_files[cue]!))).catchError((Object _) {});
  }
}

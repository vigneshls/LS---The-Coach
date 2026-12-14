import 'package:audioplayers/audioplayers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Sounds the match view plays. All are original: bat, bounce, pad, catch and stumps are synthesized by
/// tools/make_match_sfx.py for phone speakers; the cheers by tools/make_sfx.py and the crowd loop by the
/// Windows build's make_sounds.py.
enum Cue { bat, stumps, cheer, bigCheer, bounce, pad, catchBall }

/// Sound groups each with its own on/off switch. There are no voices in the game, so Players is the
/// ball on the pads and into a fielder's hands.
enum SoundGroup { bat, ball, players, crowd }

const Map<SoundGroup, String> soundGroupNames = {
  SoundGroup.bat: 'Bat',
  SoundGroup.ball: 'Ball',
  SoundGroup.players: 'Players',
  SoundGroup.crowd: 'Crowd',
};

const Map<SoundGroup, String> soundGroupHints = {
  SoundGroup.bat: 'Bat on ball',
  SoundGroup.ball: 'Ball bouncing and hitting the stumps',
  SoundGroup.players: 'Ball on the pads and into a fielder\'s hands',
  SoundGroup.crowd: 'Crowd murmur and cheers',
};

SoundGroup groupOf(Cue c) => switch (c) {
  Cue.bat => SoundGroup.bat,
  Cue.bounce || Cue.stumps => SoundGroup.ball,
  Cue.pad || Cue.catchBall => SoundGroup.players,
  Cue.cheer || Cue.bigCheer => SoundGroup.crowd,
};

/// Plays match sounds. The app sets [instance] to [AudioSfx] at start; tests keep the silent one.
abstract class Sfx {
  static Sfx instance = const NoSfx();

  /// Sound off, kept between runs. The match screen's speaker button flips it.
  static final ValueNotifier<bool> muted = ValueNotifier(false);
  static const _mutedKey = 'sound_muted';

  /// Each group's own switch, kept between runs. All sound off ([muted]) still silences everything.
  static final Map<SoundGroup, ValueNotifier<bool>> groupOn = {
    for (final g in SoundGroup.values) g: ValueNotifier(true),
  };
  static String _groupKey(SoundGroup g) => 'sound_${g.name}_on';

  /// True when a cue may play now: all sound on and its group on.
  static bool allows(Cue c) => !muted.value && groupOn[groupOf(c)]!.value;

  static Future<void> loadMuted() async {
    try {
      final p = await SharedPreferences.getInstance();
      muted.value = p.getBool(_mutedKey) ?? false;
      for (final g in SoundGroup.values) {
        groupOn[g]!.value = p.getBool(_groupKey(g)) ?? true;
      }
    } catch (_) {}
  }

  static void setGroup(SoundGroup g, bool on) {
    groupOn[g]!.value = on;
    SharedPreferences.getInstance().then((p) => p.setBool(_groupKey(g), on)).catchError((Object _) => false);
  }

  static void setMuted(bool value) {
    if (muted.value != value) toggleMuted();
  }

  static void toggleMuted() {
    muted.value = !muted.value;
    SharedPreferences.getInstance().then((p) => p.setBool(_mutedKey, muted.value)).catchError((Object _) => false);
  }

  void play(Cue cue);

  /// The crowd's murmur under the whole match: each match screen turns it on as it opens and off as
  /// it closes, so it plays while any match screen is open.
  void crowd(bool on);
}

class NoSfx implements Sfx {
  const NoSfx();
  @override
  void play(Cue cue) {}
  @override
  void crowd(bool on) {}
}

/// Real sounds on the phone.
///
/// Why 0.6.0 went quiet: every audioplayers player asked Android for audio focus by default, so each
/// new sound took focus from the one before and Android stopped it, and players were made before
/// Flutter was ready. Now the app asks for no focus (sounds mix), uses low-latency players for the
/// short cues, builds players only when first needed, and keeps a looping crowd bed under play.
class AudioSfx with WidgetsBindingObserver implements Sfx {
  AudioSfx() {
    Sfx.muted.addListener(_applyMute);
    for (final n in Sfx.groupOn.values) {
      n.addListener(_applyMute);
    }
  }

  static const files = {
    Cue.bat: 'sfx/bat.wav',
    Cue.stumps: 'sfx/stumps.wav',
    Cue.cheer: 'sfx/cheer.wav',
    Cue.bigCheer: 'sfx/cheer_big.wav',
    Cue.bounce: 'sfx/bounce.wav',
    Cue.pad: 'sfx/pad.wav',
    Cue.catchBall: 'sfx/catch.wav',
  };
  static const crowdFile = 'sfx/crowd.ogg';
  // the cheers sit under the bat, ball and catch sounds so those stay clear
  static const _volume = {Cue.bounce: 0.85, Cue.cheer: 0.55, Cue.bigCheer: 0.6};
  static const _crowdVolume = 0.07; // 20% of the 0.6.1 level (0.35), as Vignesh asked

  /// Sounds mix with each other and never stop music in other apps.
  static final _context = AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build();

  final Map<Cue, List<AudioPlayer>> _players = {};
  final Map<Cue, int> _next = {};
  AudioPlayer? _crowd;
  int _screens = 0;
  bool _ready = false, _inBackground = false;

  Future<void> _setUp() async {
    if (_ready) return;
    _ready = true;
    WidgetsBinding.instance.addObserver(this);
    try {
      await AudioPlayer.global.setAudioContext(_context);
      // load every short sound once so the first ball of a match is not silent
      await AudioCache.instance.loadAll([...files.values, crowdFile]);
    } catch (_) {}
  }

  List<AudioPlayer> _playersFor(Cue cue) => _players.putIfAbsent(cue, () {
    return [
      for (var i = 0; i < 3; i++)
        AudioPlayer()
          ..setAudioContext(_context).catchError((Object _) {})
          ..setPlayerMode(PlayerMode.lowLatency).catchError((Object _) {})
          ..setReleaseMode(ReleaseMode.stop).catchError((Object _) {}),
    ];
  });

  @override
  void play(Cue cue) {
    if (!Sfx.allows(cue) || _inBackground) return;
    _setUp().then((_) {
      final list = _playersFor(cue);
      final i = (_next[cue] ?? 0) % list.length;
      _next[cue] = i + 1;
      // sounds are a nice-to-have: never let a failed play break the match
      list[i].play(AssetSource(files[cue]!), volume: _volume[cue] ?? 1.0).catchError((Object _) {});
    });
  }

  @override
  void crowd(bool on) {
    _screens = on ? _screens + 1 : (_screens - 1).clamp(0, 99);
    _setUp().then((_) => _applyCrowd());
  }

  Future<void> _applyCrowd() async {
    try {
      final play = _screens > 0 && !Sfx.muted.value && Sfx.groupOn[SoundGroup.crowd]!.value && !_inBackground;
      if (!play) {
        await _crowd?.pause();
        return;
      }
      if (_crowd == null) {
        final p = _crowd = AudioPlayer();
        await p.setAudioContext(_context);
        await p.setReleaseMode(ReleaseMode.loop);
        await p.play(AssetSource(crowdFile), volume: _crowdVolume);
      } else {
        await _crowd!.resume();
      }
    } catch (_) {}
  }

  void _applyMute() {
    _players.forEach((cue, list) {
      if (Sfx.allows(cue)) return;
      for (final p in list) {
        p.stop().catchError((Object _) {});
      }
    });
    _applyCrowd();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // no crowd noise from a phone in a pocket
    _inBackground = state != AppLifecycleState.resumed;
    _applyCrowd();
  }
}

import 'package:flutter/foundation.dart';
import 'package:flame_audio/flame_audio.dart';

/// One sound effect asset, played through [AudioService].
class Sfx {
  static const uiClick = 'ui_click.wav';
  static const empty = 'empty.wav';
  static const reload = 'reload.wav';
  static const knife = 'knife.wav';
  static const throwA = 'throw.wav';
  static const molotov = 'molotov.wav';
  static const explosion = 'explosion.wav';
  static const pickup = 'pickup.wav';
  static const downed = 'downed.wav';
  static const revive = 'revive.wav';
  static const matchEnd = 'match_end.wav';
  static const join = 'join.wav';
  static const zombieHit = 'zombie_hit.wav';
  static const zombieDeath = 'zombie_death.wav';
  static const zombieAttack = 'zombie_attack.wav';

  /// Weapon ids in assets/data/weapons.json to their shot clip.
  static const _shots = {
    'pistol': 'shot_pistol.wav',
    'ak47': 'shot_ak.wav',
    'awm': 'shot_awm.wav',
    'minigun': 'shot_minigun.wav',
    'mp40': 'shot_mp40.wav',
    'mp5': 'shot_mp5.wav',
    'rpg7': 'shot_rpg.wav',
    'shotgun': 'shot_shotgun.wav',
  };

  static String shotFor(String weaponId) => _shots[weaponId] ?? 'shot_pistol.wav';

  /// Every clip in assets/audio/. fire_loop.wav has no event yet: the molotov
  /// hazard is a 5 s area, not a looping emitter, so it is deliberately unused.
  static const all = [
    'downed.wav', 'empty.wav', 'explosion.wav', 'join.wav', 'knife.wav',
    'match_end.wav', 'molotov.wav', 'pickup.wav', 'reload.wav', 'revive.wav',
    'shot_ak.wav', 'shot_awm.wav', 'shot_minigun.wav', 'shot_mp40.wav',
    'shot_mp5.wav', 'shot_pistol.wav', 'shot_rpg.wav', 'shot_shotgun.wav',
    'throw.wav', 'ui_click.wav', 'zombie_attack.wav', 'zombie_death.wav',
    'zombie_hit.wav',
  ];
}

/// Thin seam so tests can count plays without touching platform channels.
abstract class SoundBackend {
  Future<void> preload(List<String> assets);
  Future<void> play(String asset, double volume);
}

class FlameAudioBackend implements SoundBackend {
  /// One small pool per clip. `FlameAudio.play` built a fresh AudioPlayer for
  /// every hit and never disposed it, so a 60-zombie fight leaked native
  /// players and pushed platform-channel work onto the UI thread.
  final Map<String, AudioPool> _pools = {};

  @override
  Future<void> preload(List<String> assets) async {
    await FlameAudio.audioCache.loadAll(assets);
    for (final asset in assets) {
      try {
        _pools[asset] = await FlameAudio.createPool(
          asset,
          minPlayers: 1,
          maxPlayers: 3,
        );
      } catch (_) {
        // A clip that cannot be pooled still falls back to silence.
      }
    }
  }

  @override
  Future<void> play(String asset, double volume) async {
    final pool = _pools[asset];
    if (pool == null) return;
    try {
      await pool.start(volume: volume);
    } catch (_) {
      // A missed effect must never break gameplay.
    }
  }
}

/// Owns the audio bus: master mute and volume applied to every effect.
class AudioService {
  AudioService._();

  static final AudioService instance = AudioService._();

  SoundBackend? _backend;
  final Map<String, int> _lastPlay = {};

  /// False when the platform has no usable audio output.
  bool available = false;
  bool muted = false;
  double master = .8;
  double sfx = .8;

  /// Reserved for a music bus; no music asset ships yet.
  double music = .8;

  bool get isReady => _backend != null && available;

  Future<void> init(SoundBackend backend, {bool muted = false, double master = .8, double sfx = .8}) async {
    _backend = backend;
    this.muted = muted;
    this.master = master;
    this.sfx = sfx;
    try {
      await backend.preload(Sfx.all);
      available = true;
    } catch (_) {
      available = false;
    }
  }

  /// Test/no-device path: no backend, every play is a no-op.
  void disable() {
    _backend = null;
    available = false;
  }

  void configure({bool? muted, double? master, double? sfx, double? music}) {
    if (muted != null) this.muted = muted;
    if (master != null) this.master = master.clamp(0.0, 1.0);
    if (sfx != null) this.sfx = sfx.clamp(0.0, 1.0);
    if (music != null) this.music = music.clamp(0.0, 1.0);
  }

  double get _gain => (muted ? 0.0 : master * sfx).clamp(0.0, 1.0);

  void play(String asset, {double gain = 1}) {
    final backend = _backend;
    if (backend == null || !available) return;
    final volume = (_gain * gain).clamp(0.0, 1.0);
    if (volume <= 0) return;
    // Shots and zombie hits can arrive many times in one frame. One clip per
    // 40 ms is enough to read as a burst and stops spawning a new player for
    // every event, which was eating UI-thread time in a horde.
    final now = DateTime.now().millisecondsSinceEpoch;
    final last = _lastPlay[asset];
    if (last != null && now - last < 40) return;
    _lastPlay[asset] = now;
    backend.play(asset, volume);
  }

  @visibleForTesting
  void resetThrottle() => _lastPlay.clear();
}

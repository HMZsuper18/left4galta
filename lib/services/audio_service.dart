import 'dart:async';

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

  static const _stopAfter = Duration(milliseconds: 1200);

  @override
  Future<void> preload(List<String> assets) async {
    // Decode the files once. Players are built on first use so a menu visit
    // does not allocate SoundPool voices for clips nobody plays.
    await FlameAudio.audioCache.loadAll(assets);
  }

  Future<AudioPool?> _poolFor(String asset) async {
    final existing = _pools[asset];
    if (existing != null) return existing;
    try {
      // lowLatency uses a shared Android SoundPool: no AudioTrack thread per
      // clip. MediaPlayer mode gave one thread per pooled player, which is the
      // leak mobile saw as 4 AudioTrack threads in a degraded session.
      final pool = await AudioPool.create(
        source: AssetSource(asset),
        audioCache: FlameAudio.audioCache,
        minPlayers: 0,
        maxPlayers: 2,
        playerMode: PlayerMode.lowLatency,
      );
      _pools[asset] = pool;
      return pool;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> play(String asset, double volume) async {
    final pool = await _poolFor(asset);
    if (pool == null) return;
    try {
      final stop = await pool.start(volume: volume);
      // SoundPool mode has no completion event, so hand the voice back after
      // a short guard window. Clip lengths are well under this.
      Timer(_stopAfter, () {
        stop();
      });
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
  int _combatWindowStart = 0;
  int _combatCount = 0;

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

  static bool _isCombat(String asset) =>
      asset.startsWith('shot_') ||
      asset == Sfx.zombieHit ||
      asset == Sfx.zombieDeath ||
      asset == Sfx.zombieAttack ||
      asset == Sfx.explosion;

  void play(String asset, {double gain = 1}) {
    final backend = _backend;
    if (backend == null || !available) return;
    final volume = (_gain * gain).clamp(0.0, 1.0);
    if (volume <= 0) return;
    // Shots and zombie hits arrive many times per frame. A per-clip gap plus a
    // global combat budget keeps the platform channel quiet in a horde; each
    // play is otherwise a handful of method-channel calls on the UI thread.
    final combat = _isCombat(asset);
    final now = DateTime.now().millisecondsSinceEpoch;
    final last = _lastPlay[asset];
    if (last != null && now - last < (combat ? 55 : 40)) return;
    if (combat) {
      if (now - _combatWindowStart >= 1000) {
        _combatWindowStart = now;
        _combatCount = 0;
      }
      if (_combatCount >= 12) return;
      _combatCount++;
    }
    _lastPlay[asset] = now;
    backend.play(asset, volume);
  }

  @visibleForTesting
  void resetThrottle() {
    _lastPlay.clear();
    _combatCount = 0;
    _combatWindowStart = 0;
  }
}

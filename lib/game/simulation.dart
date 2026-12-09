import 'dart:math';
import 'dart:ui';

import '../models/game_mode.dart';
import '../models/match_config.dart';
import '../models/story_level.dart';
import '../models/weapon_data.dart';
import '../services/audio_service.dart';
import '../services/game_data.dart';
import '../services/story_levels.dart';
import 'arena.dart';
import 'match_rules.dart';
import 'match_state.dart';

class GameSimulation {
  GameSimulation({required this.config, required this.arena, required this.localId}) {
    _level = StoryLevels.forConfig(config.mode, config.level);
    state = MatchState(
      config: config,
      arena: arena,
      players: {},
      zombies: {},
      pickups: {},
      hazards: {},
      matchType: config.matchType.isEmpty ? 'none' : config.matchType,
      matchLimit: config.matchLimit,
      localId: localId,
      isHost: true,
      wave: 1,
      tier: 1,
      spawnT: 2,
    );
    _rules = MatchRules(
      type: config.matchType.isEmpty ? 'time' : config.matchType,
      limit: config.matchLimit <= 0 ? 300 : config.matchLimit,
      teamA: 'فريق أ',
      teamB: 'فريق ب',
    );
    _buildPlayers();
    _buildPickups();
    if (_level != null) {
      _initStory();
    } else if (!config.mode.isPvp) {
      spawnWave(1);
      state.spawnT = 22;
    }
  }

  static const playerSpeed = 235.0;
  static const int maxHorde = 40;
  static const reviveTime = 3.0;
  static const downTime = 10.0;
  static const deadTime = 10.0;
  static const pickupRange = 66.0;
  static const pickupRespawn = 15.0;
  static bool debugInvincible = false;

  final MatchConfig config;
  final ArenaMap arena;
  final int localId;
  late final MatchState state;
  late final MatchRules _rules;
  final _rng = Random();
  final Map<int, InputState> _inputs = {};
  int _nextZid = 1;
  int _nextPickupId = 100000;
  int _nextHazardId = 1;
  int _nextSupplyId = 500000;
  StoryLevel? _level;
  bool _wavePending = false;
  int _wavesCleared = 0;
  double _supplyTimer = 0;
  double _reachHold = 0;
  double _defendElapsed = 0;
  bool _bossSpawned = false;

  MatchRules get rules => _rules;

  void setInput(int peerId, InputState input) {
    _inputs[peerId] = input;
  }

  void _buildPlayers() {
    for (var i = 0; i < config.assignments.length; i++) {
      final assignment = config.assignments[i];
      final members = assignment.members
          .map((m) => PlayerMember(
                peerId: (m['peer'] as num).toInt(),
                role: m['role'] as String? ?? 'full',
              ))
          .toList();
      final spawn = arena.spawns.isEmpty ? const Offset(960, 576) : arena.spawns[i % arena.spawns.length];
      final player = PlayerState(
        id: assignment.id,
        name: assignment.name,
        team: assignment.team,
        members: members,
        pos: spawn,
      );
      final weapon = GameData.instance.weapons['pistol'];
      if (weapon != null) {
        player.gunId = weapon.id;
        player.ammo = weapon.magSize;
        player.spare = weapon.magazines;
      }
      state.players[player.id] = player;
    }
  }

  void _buildPickups() {
    for (final p in arena.pickups) {
      state.pickups[p.id] = PickupState(
        id: p.id,
        kind: p.kind,
        weaponId: p.weapon,
        pos: p.pos,
      );
    }
  }

  void _initStory() {
    final level = _level!;
    state.levelIndex = level.index;
    state.levelTitle = level.title;
    state.levelChapter = level.chapter;
    state.objectiveType = level.objective.name;
    state.objectiveText = level.objectiveText;
    state.objectiveTarget = switch (level.objective) {
      StoryObjective.survive => level.waves,
      StoryObjective.kill => level.target,
      StoryObjective.collect => level.target,
      StoryObjective.reach => level.duration.round(),
      StoryObjective.defend => level.duration.round(),
      StoryObjective.boss => 1,
      StoryObjective.escape => 1,
    };
    state.objectiveProgress = 0;
    state.objectiveActive = true;
    state.objectiveTime = 0;
    state.objectiveMaxTime = level.duration;
    if (level.objective == StoryObjective.defend) {
      state.generatorMaxHp = level.target.toDouble();
      state.generatorHp = state.generatorMaxHp;
      state.generatorAlive = true;
      state.objectivePos = arena.spawns.isEmpty ? const Offset(960, 576) : arena.spawns.first;
      state.objectiveRadius = 96;
    } else if (level.objective == StoryObjective.reach) {
      state.objectivePos = _openPositionNear(Offset(arena.width - 220, arena.height / 2));
      state.objectiveRadius = 110;
    }
    if (level.objective == StoryObjective.collect) {
      _spawnSupply();
      _spawnSupply();
      _supplyTimer = 2.5;
    }
    _spawnStoryWave();
    if (_continuousObjective(level.objective)) state.spawnT = 5;
  }

  bool _continuousObjective(StoryObjective objective) {
    return objective == StoryObjective.kill ||
        objective == StoryObjective.collect ||
        objective == StoryObjective.reach ||
        objective == StoryObjective.defend;
  }

  void _spawnStoryWave({int maxCount = 24}) {
    final level = _level!;
    final tier = level.tier.clamp(1, 6);
    final pool = GameData.instance.zombies.values
        .where((z) => z.tier <= tier && z.id != 'boaster')
        .toList();
    if (pool.isEmpty) return;
    final base = 5 + _wavesCleared + level.spawnBoost;
    final count = (base * squadScale).round().clamp(3, 26);
    final allowed = min(count, maxCount);
    for (var i = 0; i < allowed; i++) {
      final data = pool[_rng.nextInt(pool.length)];
      spawnZombie(data.id, _edgePosition(), tier, level.index);
    }
    _wavePending = true;
    state.spawnT = 0;
  }

  /// Story waves are tuned around a full 2-player co-op squad. Only a solo
  /// phone gets a trimmed budget (0.6); 2, 3 and 4 phones keep the authored
  /// count (1.0) so the existing co-op balance is not disturbed.
  double get squadScale {
    final phones = config.players.isNotEmpty
        ? config.players.length
        : state.players.values.fold<int>(0, (n, pawn) => n + pawn.members.length);
    return phones <= 1 ? .6 : 1.0;
  }

  void _updateStorySpawner(double dt) {
    final level = _level!;
    if (state.ended || state.escapeChoicePending || _bossSpawned) return;

    if (level.objective == StoryObjective.reach) {
      _updateReach(dt);
      if (state.ended) return;
    } else if (level.objective == StoryObjective.defend) {
      _updateDefend(dt);
      if (state.ended) return;
    } else if (level.objective == StoryObjective.collect) {
      _supplyTimer -= dt;
      if (_supplyTimer <= 0 && _visibleSupplyCount() < 6) {
        _spawnSupply();
        _supplyTimer = 3.5;
      }
    }

    if (_continuousObjective(level.objective)) {
      state.spawnT -= dt;
      if (state.spawnT <= 0 && state.zombies.length < 24) {
        _spawnStoryWave(maxCount: 24 - state.zombies.length);
        state.spawnT = level.objective == StoryObjective.kill ? 7 : 10;
      }
      return;
    }

    if (state.zombies.isEmpty && _wavePending) {
      _wavePending = false;
      _wavesCleared++;
      if (level.objective == StoryObjective.survive) {
        state.objectiveProgress = _wavesCleared;
        if (_wavesCleared >= level.waves) {
          _finishLevel(true);
          return;
        }
      }
      if (level.objective == StoryObjective.boss && _wavesCleared >= level.waves) {
        _spawnBoss();
        return;
      }
      if (level.objective == StoryObjective.escape && _wavesCleared >= level.waves) {
        state.escapeChoicePending = true;
        state.objectiveProgress = 1;
        return;
      }
      state.spawnT = 6;
    }

    if (state.spawnT > 0) {
      state.spawnT -= dt;
    } else if (state.zombies.isEmpty && !_wavePending) {
      _spawnStoryWave();
    }
  }

  void _updateReach(double dt) {
    final level = _level!;
    var inside = false;
    for (final p in state.players.values) {
      if (!p.combatReady) continue;
      if ((p.pos - state.objectivePos).distance <= state.objectiveRadius) {
        inside = true;
        break;
      }
    }
    if (inside) {
      _reachHold += dt;
    } else {
      _reachHold = max(0, _reachHold - dt * .75);
    }
    state.objectiveProgress = _reachHold.floor();
    state.objectiveTime = _reachHold;
    if (_reachHold >= level.duration) _finishLevel(true);
  }

  void _updateDefend(double dt) {
    if (!state.generatorAlive) return;
    _defendElapsed += dt;
    state.objectiveProgress = _defendElapsed.floor();
    state.objectiveTime = _defendElapsed;
    if (_defendElapsed >= _level!.duration) _finishLevel(true);
  }

  void _damageGenerator(double amount) {
    if (debugInvincible || !state.generatorAlive) return;
    state.generatorHp -= amount;
    if (state.generatorHp <= 0) {
      state.generatorHp = 0;
      state.generatorAlive = false;
      _finishLevel(false, 'المولد اتكسر');
    }
  }

  int _visibleSupplyCount() {
    return state.pickups.values.where((p) => p.kind == 'supply' && p.visible).length;
  }

  void _spawnSupply() {
    final pos = _randomOpenPosition();
    final id = _nextSupplyId++;
    state.pickups[id] = PickupState(id: id, kind: 'supply', weaponId: '', pos: pos);
  }

  Offset _openPositionNear(Offset desired) {
    for (var ring = 0.0; ring <= 480; ring += 40) {
      final steps = ring == 0 ? 1 : 8;
      for (var i = 0; i < steps; i++) {
        final angle = i * (2 * pi / steps);
        final p = desired + Offset(cos(angle), sin(angle)) * ring;
        if (p.dx < 80 || p.dy < 80 || p.dx > arena.width - 80 || p.dy > arena.height - 80) continue;
        if (arena.walls.every((w) => !w.inflate(48).contains(p))) return p;
      }
    }
    return desired;
  }

  String _finaleText() {
    return config.mode == GameMode.story4
        ? 'هربتوا كلكم، وانتهى الموسم الأول'
        : 'هربت أنت وصاحبك، وانتهى الموسم الأول';
  }

  Offset _randomOpenPosition() {
    for (var i = 0; i < 40; i++) {
      final p = Offset(
        120 + _rng.nextDouble() * (arena.width - 240),
        120 + _rng.nextDouble() * (arena.height - 240),
      );
      var blocked = false;
      for (final wall in arena.walls) {
        if (wall.inflate(36).contains(p)) {
          blocked = true;
          break;
        }
      }
      if (!blocked) return p;
    }
    return Offset(arena.width / 2, arena.height / 2);
  }

  void _spawnBoss() {
    final bossWave = config.mode == GameMode.story4 ? 4 : 1;
    final z = spawnZombie('boaster', _edgePosition(), 6, bossWave);
    _bossSpawned = true;
    if (z == null) {
      _finishLevel(true);
      return;
    }
    state.bossId = z.zid;
    state.bossHp = z.hp;
    state.bossMaxHp = z.maxHp;
    state.objectiveType = 'boss';
    state.objectiveText = 'اقتل بوستر امبوستر';
    state.objectiveTarget = 1;
    state.objectiveProgress = 0;
    final guards = config.mode == GameMode.story4 ? 8 : 5;
    for (var i = 0; i < guards; i++) {
      spawnZombie(i.isEven ? 'armored' : 'brute', _edgePosition(), 6, bossWave);
    }
  }

  void chooseEscape(String side) {
    if (_level?.objective != StoryObjective.escape || state.ended || !state.escapeChoicePending) return;
    state.escapeChoicePending = false;
    state.escapeSide = side;
    if (side == 'left') {
      _finishLevel(false, 'الحراس قتلوك. جرّب الطريق الأيمن');
      return;
    }
    _spawnBoss();
  }

  void _finishLevel(bool success, [String? message]) {
    if (state.ended) return;
    AudioService.instance.play(Sfx.matchEnd, gain: .9);
    state.ended = true;
    state.objectiveActive = false;
    state.levelComplete = success;
    state.levelFailed = !success;
    state.resultText = message ??
        (success
            ? (_level?.isFinale == true ? _finaleText() : 'أحسنت!')
            : 'فشلت المرحلة');
    state.scoreLine = _level == null ? '' : '${_level!.title} • ${_level!.objectiveShort}';
  }

  void _checkTeamWipe() {
    if (_level == null || state.ended) return;
    final alive = state.players.values.any((p) => !p.dead && !p.downed);
    if (!alive) _finishLevel(false);
  }

  void update(double dt) {
    if (state.ended) return;
    state.tick++;
    _updateEffects(dt);
    _updateHazards(dt);
    _updatePlayers(dt);
    if (!config.mode.isPvp) {
      _updateZombies(dt);
      if (_level != null) {
        _updateStorySpawner(dt);
      } else {
        _updateSpawner(dt);
      }
    }
    _updatePickups(dt);
    if (config.mode.isPvp) {
      _rules.tick(dt);
      if (_rules.ended) _finishMatch();
    }
    state.elapsed = _rules.elapsed;
    state.scoreA = _rules.scoreA;
    state.scoreB = _rules.scoreB;
    if (config.mode.isPvp) {
      state.matchType = _rules.type;
      state.matchLimit = _rules.limit;
    }
  }

  void _updateEffects(double dt) {
    // Tick timers in place. This rebuilt a ShotEffect object for every live
    // effect on every 60 Hz step, which was pure GC churn during fights.
    final list = state.effects;
    for (var i = list.length - 1; i >= 0; i--) {
      final e = list[i];
      e.ttl -= dt;
      if (e.ttl <= 0) list.removeAt(i);
    }
  }

  void _updateHazards(double dt) {
    for (final hazard in state.hazards.values.toList()) {
      hazard.ttl -= dt;
      hazard.damageT -= dt;
      if (hazard.damageT <= 0) {
        hazard.damageT = .45;
        for (final p in state.players.values) {
          if (!p.combatReady) continue;
          if ((p.pos - hazard.pos).distance <= hazard.radius) {
            _damagePlayer(p, 8, -1, -1, true, hazard.pos, 'molotov');
          }
        }
        for (final z in state.zombies.values.toList()) {
          if ((z.pos - hazard.pos).distance <= hazard.radius) {
            _damageZombie(z, 12, hazard.pos, true, 'molotov', -1, -1);
          }
        }
      }
      if (hazard.ttl <= 0) state.hazards.remove(hazard.id);
    }
  }

  void _updatePlayers(double dt) {
    for (final p in state.players.values) {
      if (p.fireCd > 0) p.fireCd -= dt;
      if (p.knifeCd > 0) p.knifeCd -= dt;
      if (p.gasT > 0) p.gasT -= dt;
      if (p.pinT > 0) p.pinT -= dt;
      if (p.hurtT > 0) p.hurtT -= dt;
      if (p.reloadT > 0) {
        p.reloadT -= dt;
        if (p.reloadT <= 0 && p.spare > 0) {
          p.spare--;
          final wd = GameData.instance.weapons[p.gunId];
          p.ammo = wd?.magSize ?? p.ammo;
          AudioService.instance.play(Sfx.reload, gain: .7);
        }
      }
      if (p.dead) {
        p.deadT -= dt;
        if (p.deadT <= 0) _respawn(p);
        continue;
      }
      if (p.downed) {
        p.downedT -= dt;
        p.reviveProgress = 0;
        if (p.downedT <= 0) _killPlayer(p);
        continue;
      }
      if (p.huggedBy >= 0) {
        final z = state.zombies[p.huggedBy];
        if (z == null || z.hp <= 0) p.huggedBy = -1;
        continue;
      }
      if (p.pinT > 0) continue;
      if (p.knock.distance > 1) {
        final step = p.knock * dt;
        p.pos = _moveWithWalls(p.pos, step, 20);
        p.knock *= .82;
        if (p.knock.distance < 2) p.knock = Offset.zero;
        continue;
      }
      final input = _mergedInput(p);
      if (input.aim.distance > .12) {
        p.aim = input.aim / input.aim.distance;
      } else if (input.move.distance > .12) {
        // With the aim stick released the pawn faces where it walks.
        p.aim = input.move / input.move.distance;
      }
      final weapon = GameData.instance.weapons[p.gunId];
      if (weapon != null) {
        // A magazine that runs dry while the trigger is held reloads itself.
        // Otherwise the gun looks broken until the player finds the button.
        if (p.ammo <= 0 && p.spare > 0 && p.reloadT <= 0) {
          _tryReload(p, weapon);
        }
        final wantsFire = weapon.automatic ? input.shoot : input.shootPressed;
        if (wantsFire) _tryFire(p, weapon);
        if (input.reload) _tryReload(p, weapon);
      } else {
        if (input.shoot || input.shootPressed) _tryKnife(p);
      }
      if (input.interactPressed) _tryInteract(p);
      if (input.interact) _tryRevive(p, dt);
      final speed = playerSpeed * (p.gasT > 0 ? .58 : 1);
      if (input.move.distance > .12) {
        final dir = input.move / input.move.distance;
        p.pos = _moveWithWalls(p.pos, dir * speed * dt, 20);
      }
    }
  }

  InputState _mergedInput(PlayerState p) {
    InputState? mover;
    InputState? gunner;
    InputState? full;
    for (final member in p.members) {
      final input = _inputs[member.peerId];
      if (input == null) continue;
      switch (member.role) {
        case 'mover':
          mover = input;
        case 'gunner':
          gunner = input;
        default:
          full = input;
      }
    }
    final a = full ?? mover;
    final b = full ?? gunner;
    return InputState(
      move: a?.move ?? Offset.zero,
      aim: b?.aim ?? Offset.zero,
      shoot: b?.shoot ?? false,
      shootPressed: b?.shootPressed ?? false,
      reload: b?.reload ?? false,
      interact: a?.interact ?? false,
      interactPressed: a?.interactPressed ?? false,
    );
  }

  void _tryFire(PlayerState p, WeaponData weapon) {
    if (p.reloadT > 0 || p.fireCd > 0 || p.ammo <= 0) {
      if (p.ammo <= 0 && p.spare > 0) {
        _tryReload(p, weapon);
      } else if (p.ammo <= 0) {
        // Completely dry: the player still has a knife, so a held trigger
        // keeps attacking instead of only clicking an empty chamber.
        _tryKnife(p);
      }
      return;
    }
    p.ammo--;
    p.fireCd = weapon.fireInterval;
    AudioService.instance.play(Sfx.shotFor(weapon.id), gain: .9);
    _fireWeapon(p, weapon);
    // Keep the empty gun in hand. It used to disappear here, which read as
    // the weapon evaporating; the player can still knife with it equipped.
  }

  void _fireWeapon(PlayerState p, WeaponData weapon) {
    final baseAngle = atan2(p.aim.dy, p.aim.dx);
    if (weapon.projectileSpeed > 0 || weapon.explosionRadius > 0) {
      final from = p.pos + p.aim * 18;
      final endpoint = _rayEndpoint(from, p.aim, weapon.rangePx);
      final hit = _firstHit(from, endpoint, p, weapon.rangePx);
      final at = hit?.point ?? endpoint;
      _explode(at, weapon.explosionRadius <= 0 ? 80 : weapon.explosionRadius, weapon.damage, p.team, p.firstPeer, weapon.id);
      _addEffect(from, at, const Color(0xFFFFB347), .22);
      return;
    }
    for (var pellet = 0; pellet < weapon.pellets; pellet++) {
      final spread = (weapon.spreadDeg * (pi / 180)) * (_rng.nextDouble() * 2 - 1);
      final angle = baseAngle + spread;
      final dir = Offset(cos(angle), sin(angle));
      final from = p.pos + dir * 18;
      final to = _rayEndpoint(from, dir, weapon.rangePx);
      final hit = _firstHit(from, to, p, weapon.rangePx);
      if (hit != null) {
        if (hit.zombie != null) {
          _damageZombie(hit.zombie!, weapon.damage, from, false, weapon.id, p.firstPeer, p.team);
        } else if (hit.player != null) {
          _damagePlayer(hit.player!, weapon.damage, p.team, p.firstPeer, false, from, weapon.id);
        }
        _addEffect(from, hit.point, const Color(0xFFFFE9A8), .08);
      } else {
        _addEffect(from, to, const Color(0x88FFF1C9), .05);
      }
    }
  }

  void _tryReload(PlayerState p, WeaponData weapon) {
    if (p.reloadT > 0 || p.spare <= 0 || p.ammo >= weapon.magSize) return;
    p.reloadT = weapon.reloadTime;
  }

  void _tryKnife(PlayerState p) {
    if (p.knifeCd > 0) return;
    p.knifeCd = .6;
    AudioService.instance.play(Sfx.knife, gain: .8);
    final from = p.pos;
    final to = from + p.aim * 70;
    final hit = _firstHit(from, to, p, 70);
    if (hit != null) {
      if (hit.zombie != null) {
        _damageZombie(hit.zombie!, 45, from, false, 'knife', p.firstPeer, p.team);
      } else if (hit.player != null) {
        _damagePlayer(hit.player!, 45, p.team, p.firstPeer, false, from, 'knife');
      }
    }
    _addEffect(from + p.aim * 20, to, const Color(0xFFFFF4D6), .08);
  }

  void _tryInteract(PlayerState p) {
    PickupState? nearest;
    var best = pickupRange;
    for (final pickup in state.pickups.values) {
      if (!pickup.visible) continue;
      final d = (pickup.pos - p.pos).distance;
      if (d <= best) {
        best = d;
        nearest = pickup;
      }
    }
    if (nearest != null && nearest.kind == 'supply') {
      nearest.visible = false;
      nearest.respawnT = 1e9;
      final level = _level;
      if (level != null && level.objective == StoryObjective.collect) {
        state.objectiveProgress++;
        if (state.objectiveProgress >= level.target) {
          _finishLevel(true);
          return;
        }
      }
      return;
    }
    if (nearest == null) {
      if (p.molotov) {
        p.molotov = false;
        final target = p.pos + p.aim * 280;
        state.hazards[_nextHazardId] = HazardState(id: _nextHazardId, pos: target, radius: 100, ttl: 5);
        _nextHazardId++;
        AudioService.instance.play(Sfx.throwA, gain: .8);
        AudioService.instance.play(Sfx.molotov, gain: .8);
        _addEffect(p.pos, target, const Color(0xFFFF7A3D), .2);
      }
      // No target: the hand does nothing. It used to drop the equipped gun,
      // which looked like the weapon had vanished by itself.
      return;
    }
    if (nearest.kind == 'molotov') {
      AudioService.instance.play(Sfx.pickup, gain: .8);
      p.molotov = true;
      _consumePickup(nearest);
      return;
    }
    final weapon = GameData.instance.weapons[nearest.weaponId];
    if (weapon == null) return;
    AudioService.instance.play(Sfx.pickup, gain: .8);
    if (p.gunId.isNotEmpty) {
      _spawnDroppedPickup(p.gunId, p.pos + p.aim * 28, p.ammo, p.spare);
    }
    p.gunId = weapon.id;
    p.ammo = nearest.ammo < 0 ? weapon.magSize : nearest.ammo;
    p.spare = nearest.spare < 0 ? weapon.magazines : nearest.spare;
    p.molotov = false;
    p.reloadT = 0;
    _consumePickup(nearest);
  }

  void _consumePickup(PickupState pickup) {
    if (pickup.respawns) {
      pickup.visible = false;
      pickup.respawnT = pickupRespawn;
    } else {
      // A weapon dropped by a player is gone for good once it is picked up.
      state.pickups.remove(pickup.id);
    }
  }

  void _tryRevive(PlayerState p, double dt) {
    PlayerState? target;
    var best = 70.0;
    for (final other in state.players.values) {
      if (other.id == p.id || other.team != p.team || !other.downed) continue;
      final d = (other.pos - p.pos).distance;
      if (d < best) {
        best = d;
        target = other;
      }
    }
    if (target == null) {
      p.reviveProgress = 0;
      return;
    }
    p.reviveProgress += dt;
    if (p.reviveProgress >= reviveTime) {
      p.reviveProgress = 0;
      target.downed = false;
      target.hp = target.maxHp * .35;
      target.downedT = 0;
      AudioService.instance.play(Sfx.revive, gain: .9);
    }
  }

  void _updatePickups(double dt) {
    for (final p in state.pickups.values) {
      if (p.visible || !p.respawns) continue;
      p.respawnT -= dt;
      if (p.respawnT <= 0) {
        p.visible = true;
        p.respawnT = 0;
      }
    }
  }

  void _updateSpawner(double dt) {
    state.spawnT -= dt;
    if (state.spawnT <= 0) {
      state.wave++;
      state.tier = min(6, 1 + state.wave ~/ 2);
      state.spawnT = 22;
      spawnWave(state.tier);
    }
  }

  void spawnWave(int tierOverride) {
    final tier = tierOverride.clamp(1, 6);
    final pool = GameData.instance.zombies.values.where((z) => z.tier <= tier).toList();
    if (pool.isEmpty) return;
    final count = min(28, 4 + state.wave + tier);
    for (var i = 0; i < count; i++) {
      final data = pool[_rng.nextInt(pool.length)];
      spawnZombie(data.id, _edgePosition(), tier, state.wave);
    }
  }

  ZombieState? spawnZombie(String dataId, Offset pos, int tier, int wave) {
    final data = GameData.instance.zombies[dataId];
    if (data == null) return null;
    // A hard alive cap, not just a per-wave number. Late waves could stack
    // 60+ zombies on the UI isolate, which is where the 10 fps matches came
    // from; kills free slots for the next spawn. The boss always gets a slot.
    if (state.zombies.length >= maxHorde && dataId != 'boaster') return null;
    final scale = 1 + .12 * (tier - 1) + .05 * (wave - 1);
    final z = ZombieState(
      zid: _nextZid++,
      dataId: data.id,
      pos: pos,
      hp: data.baseHp * scale,
      maxHp: data.baseHp * scale,
      tier: tier,
      wave: wave,
    );
    state.zombies[z.zid] = z;
    return z;
  }

  /// Local wall avoidance. A wall in the way makes the direct step short, so
  /// the zombie slides perpendicular along that wall until the direct path is
  /// clear again. The side is persisted per zombie so it does not oscillate at
  /// a corner, and neighbours split evenly between the two directions.
  Offset _chaseStep(ZombieState z, Offset target, double step, double radius) {
    final delta = target - z.pos;
    final dist = delta.distance;
    if (dist < 1) return z.pos;
    final heading = atan2(delta.dy, delta.dx);
    final direct = _moveWithWalls(z.pos, Offset(cos(heading), sin(heading)) * step, radius);
    if ((direct - z.pos).distance > step * .5) {
      z.wallSide = 0;
      return direct;
    }
    if (z.wallSide == 0) z.wallSide = z.zid.isEven ? 1 : -1;
    for (final turn in [pi / 2, pi / 4, 3 * pi / 4]) {
      final angle = heading + turn * z.wallSide;
      final candidate = _moveWithWalls(z.pos, Offset(cos(angle), sin(angle)) * step, radius);
      if ((candidate - z.pos).distance > step * .35) return candidate;
    }
    // That side is walled too (inside corner): turn around.
    z.wallSide = -z.wallSide;
    final angle = heading + (pi / 2) * z.wallSide;
    return _moveWithWalls(z.pos, Offset(cos(angle), sin(angle)) * step, radius);
  }

  /// Reused across steps. The horde loop may spawn screamers, so it cannot
  /// iterate the live map, but it must not allocate a fresh list every tick.
  final List<ZombieState> _zombieScratch = [];

  void _updateZombies(double dt) {
    _zombieScratch
      ..clear()
      ..addAll(state.zombies.values);
    for (final z in _zombieScratch) {
      final data = GameData.instance.zombies[z.dataId];
      if (data == null) continue;
      z.cooldown -= dt;
      z.abilityT -= dt;
      if (z.attackT > 0) z.attackT -= dt;
      if (z.hitT > 0) z.hitT -= dt;
      if (z.grabbedPawn >= 0) {
        final pawn = state.players[z.grabbedPawn];
        if (pawn == null || pawn.huggedBy != z.zid) {
          z.grabbedPawn = -1;
        } else {
          continue;
        }
      }
      final target = _nearestPlayer(z.pos);
      if (target == null) continue;
      final defend = _level?.objective == StoryObjective.defend && state.generatorAlive;
      final targetPos = defend ? state.objectivePos : target.pos;
      final toTarget = targetPos - z.pos;
      final dist = toTarget.distance;
      if (dist > .1) z.rotation = atan2(toTarget.dy, toTarget.dx);
      final behavior = data.behavior;
      if (behavior == 'spitter' && dist > 160 && dist < 560 && z.abilityT <= 0) {
        z.abilityT = 2.6;
        z.attackT = ZombieState.attackAnim;
        _damagePlayer(target, data.baseDamage, -1, -1, false, z.pos, 'spitter');
        _addEffect(z.pos, target.pos, const Color(0xFFB6E34A), .18);
        continue;
      }
      if (behavior == 'screamer' && z.abilityT <= 0) {
        z.abilityT = 8;
        z.attackT = ZombieState.attackAnim;
        final budget = (maxHorde - state.zombies.length).clamp(0, 3);
        for (var i = 0; i < budget; i++) {
          final p = z.pos + Offset(_rng.nextDouble() * 160 - 80, _rng.nextDouble() * 160 - 80);
          spawnZombie('normal', p, state.tier, state.wave);
        }
      }
      if (behavior == 'reviver' && z.abilityT <= 0) {
        z.abilityT = 7;
        z.attackT = ZombieState.attackAnim;
        for (final other in state.zombies.values) {
          if (other.zid == z.zid) continue;
          if ((other.pos - z.pos).distance < 220) other.hp = min(other.maxHp, other.hp + 18);
        }
      }
      if (behavior == 'titan' && dist < 150 && z.abilityT <= 0) {
        z.abilityT = 4;
        z.attackT = ZombieState.attackAnim;
        for (final p in state.players.values) {
          if ((p.pos - z.pos).distance < 170) {
            _damagePlayer(p, 26, -1, -1, true, z.pos, 'titan');
            p.knock = _norm(p.pos - z.pos) * 420;
          }
        }
      }
      if (behavior == 'charger' && dist < 380 && z.abilityT <= 0) {
        z.abilityT = 3.2;
        z.attackT = ZombieState.attackAnim;
        final dir = toTarget / max(1, dist);
        z.pos = _moveWithWalls(z.pos, dir * min(dist - 30, 220), data.radius);
        _damagePlayer(target, data.baseDamage * .8, -1, -1, false, z.pos, 'charger');
        target.knock = dir * 300;
        continue;
      }
      if (behavior == 'leaper' && dist < 300 && z.abilityT <= 0) {
        z.abilityT = 2.8;
        z.attackT = ZombieState.attackAnim;
        final dir = toTarget / max(1, dist);
        z.pos = _moveWithWalls(z.pos, dir * min(dist - 20, 180), data.radius);
        continue;
      }
      if (dist > data.attackRange * .9) {
        final step = data.baseSpeed * (1 + .03 * (z.tier - 1)) * dt;
        z.pos = _chaseStep(z, targetPos, step, data.radius);
      } else if (z.cooldown <= 0) {
        z.cooldown = data.attackCooldown;
        z.attackT = ZombieState.attackAnim;
        if (defend) {
          _damageGenerator(data.baseDamage * (1 + .12 * (z.tier - 1) + .05 * (z.wave - 1)));
        } else if (behavior == 'hugger' && target.huggedBy < 0) {
          target.huggedBy = z.zid;
          z.grabbedPawn = target.id;
          _dropForHug(target);
        } else {
          AudioService.instance.play(Sfx.zombieAttack, gain: .7);
          _damagePlayer(target, data.baseDamage * (1 + .12 * (z.tier - 1) + .05 * (z.wave - 1)), -1, -1, false, z.pos, 'zombie');
        }
      }
    }
  }

  PlayerState? _nearestPlayer(Offset pos) {
    PlayerState? best;
    var dist = double.infinity;
    for (final p in state.players.values) {
      if (!p.combatReady) continue;
      final d = (p.pos - pos).distance;
      if (d < dist) {
        dist = d;
        best = p;
      }
    }
    return best;
  }

  void _dropForHug(PlayerState p) {
    if (p.gunId.isEmpty) return;
    _spawnDroppedPickup(p.gunId, p.pos + const Offset(0, 24), p.ammo, p.spare);
    p.gunId = '';
    p.ammo = 0;
    p.spare = 0;
    p.reloadT = 0;
  }

  void _damageZombie(ZombieState z, double amount, Offset source, bool area, String weaponId, int attackerPeer, int attackerTeam) {
    if (!state.zombies.containsKey(z.zid)) return;
    final data = GameData.instance.zombies[z.dataId];
    if (data == null) return;
    var real = amount;
    if (data.behavior == 'armored' && !area) real *= .45;
    if (data.behavior == 'brute') real *= .85;
    z.hp -= real;
    z.hitT = .12;
    if (z.zid == state.bossId) state.bossHp = max(0, z.hp);
    if (z.hp <= 0) {
      _killZombie(z, source, attackerPeer, attackerTeam);
    } else {
      AudioService.instance.play(Sfx.zombieHit, gain: .6);
    }
  }

  void _killZombie(ZombieState z, Offset source, int attackerPeer, int attackerTeam) {
    AudioService.instance.play(Sfx.zombieDeath, gain: .75);
    final data = GameData.instance.zombies[z.dataId];
    state.zombies.remove(z.zid);
    final level = _level;
    if (level != null) {
      if (z.zid == state.bossId) {
        state.bossHp = 0;
        _finishLevel(true);
        return;
      }
      if (level.objective == StoryObjective.kill) {
        state.objectiveProgress++;
        if (state.objectiveProgress >= level.target) {
          _finishLevel(true);
          return;
        }
      }
    }
    if (data == null) return;
    switch (data.behavior) {
      case 'exploder':
        _explode(z.pos, 130, 55, -1, -1, 'exploder');
      case 'gasbag':
        state.hazards[_nextHazardId] = HazardState(id: _nextHazardId++, pos: z.pos, radius: 120, ttl: 6);
      case 'splitter':
        for (var i = 0; i < 2; i++) {
          spawnZombie('normal', z.pos + Offset(_rng.nextDouble() * 80 - 40, _rng.nextDouble() * 80 - 40), z.tier, z.wave);
        }
      case 'hugger':
        for (final p in state.players.values) {
          if (p.huggedBy == z.zid) p.huggedBy = -1;
        }
    }
  }

  void _damagePlayer(PlayerState p, double amount, int sourceTeam, int attackerPeer, bool area, Offset source, String weaponId) {
    if (debugInvincible || p.dead || p.downed) return;
    if (sourceTeam == p.team && !area) return;
    // A swarm standing on one player used to land every bite on the same
    // tick and delete a full health bar in about two seconds. A short mercy
    // window keeps one zombie ring threatening without being instant death.
    // PvP shots are not affected.
    if (sourceTeam < 0 && p.hurtT > 0) return;
    if (sourceTeam < 0) p.hurtT = .5;
    p.hp -= amount;
    p.lastAttackerPeer = attackerPeer;
    p.lastAttackerTeam = sourceTeam;
    if (p.hp <= 0) {
      p.hp = 0;
      p.reloadT = 0;
      if (p.huggedBy >= 0) {
        state.zombies[p.huggedBy]?.grabbedPawn = -1;
        p.huggedBy = -1;
      }
      // Nobody is left to pick a lone player up, so the 10s downed limbo would
      // just stall the run. Fail the level straight away instead.
      if (_isSoloRun) {
        _killPlayer(p);
        return;
      }
      p.downed = true;
      p.downedT = downTime;
      AudioService.instance.play(Sfx.downed, gain: .9);
      _checkTeamWipe();
    }
  }

  bool get _isSoloRun => _level != null && state.players.length <= 1;

  /// Test hook: applies damage through the normal death/wipe pipeline.
  void debugDamagePlayer(int playerId, double amount) {
    final p = state.players[playerId];
    if (p == null) return;
    _damagePlayer(p, amount, -1, -1, false, p.pos, 'debug');
  }

  void _killPlayer(PlayerState p) {
    p.downed = false;
    p.dead = true;
    p.deadT = deadTime;
    p.hp = 0;
    // Leave the weapon where the player fell so a co-op partner can recover
    // it. Respawning with a pistol is fine; silently deleting an AWM is not.
    if (p.gunId.isNotEmpty) {
      _spawnDroppedPickup(p.gunId, p.pos, p.ammo, p.spare);
      p.gunId = '';
      p.ammo = 0;
      p.spare = 0;
    }
    if (config.mode.isPvp) {
      _rules.registerKill(p.lastAttackerTeam, p.team, p.lastAttackerPeer, p.firstPeer);
      if (_rules.ended) _finishMatch();
    } else {
      _checkTeamWipe();
    }
  }

  void _respawn(PlayerState p) {
    p.dead = false;
    p.downed = false;
    p.hp = p.maxHp;
    p.gasT = 0;
    p.pinT = 0;
    p.huggedBy = -1;
    p.lastAttackerPeer = -1;
    p.lastAttackerTeam = -1;
    final spawn = arena.spawns.isEmpty ? const Offset(960, 576) : arena.spawns[p.id % arena.spawns.length];
    p.pos = spawn;
    p.gunId = 'pistol';
    final weapon = GameData.instance.weapons['pistol'];
    p.ammo = weapon?.magSize ?? 12;
    p.spare = weapon?.magazines ?? 5;
    p.molotov = false;
  }

  void _finishMatch() {
    if (state.ended) return;
    state.ended = true;
    state.resultText = _rules.resultText;
    state.scoreLine = _rules.scoreLine;
  }

  void _explode(Offset center, double radius, double damage, int sourceTeam, int attackerPeer, String weaponId) {
    AudioService.instance.play(Sfx.explosion, gain: .9);
    for (final z in state.zombies.values.toList()) {
      if ((z.pos - center).distance <= radius) {
        _damageZombie(z, damage, center, true, weaponId, attackerPeer, sourceTeam);
      }
    }
    for (final p in state.players.values) {
      if ((p.pos - center).distance <= radius) {
        _damagePlayer(p, damage, sourceTeam, attackerPeer, true, center, weaponId);
        p.knock = _norm(p.pos - center) * 380;
      }
    }
    _addEffect(center + const Offset(-24, 0), center + const Offset(24, 0), const Color(0xFFFF7A3D), .3);
  }

  Offset _norm(Offset v) {
    final d = v.distance;
    return d < .001 ? Offset.zero : v / d;
  }

  Offset _rayEndpoint(Offset from, Offset dir, double range) {
    var best = range;
    for (final wall in arena.walls) {
      final d = _rayRectDistance(from, dir, wall);
      if (d != null && d < best) best = d;
    }
    return from + dir * best;
  }

  ({ZombieState? zombie, PlayerState? player, Offset point})? _firstHit(Offset from, Offset to, PlayerState shooter, double range) {
    final dir = to - from;
    final len = dir.distance;
    if (len < 1) return null;
    final n = dir / len;
    var wallDist = len;
    for (final wall in arena.walls) {
      final d = _rayRectDistance(from, n, wall);
      if (d != null && d < wallDist) wallDist = d;
    }
    ZombieState? bestZ;
    PlayerState? bestP;
    var bestDist = wallDist;
    if (!config.mode.isPvp) {
      for (final z in state.zombies.values) {
        final data = GameData.instance.zombies[z.dataId];
        if (data == null) continue;
        final d = _rayCircleDistance(from, n, z.pos, data.radius);
        if (d != null && d < bestDist) {
          bestDist = d;
          bestZ = z;
        }
      }
    } else {
      for (final p in state.players.values) {
        if (p.id == shooter.id || p.dead || p.downed) continue;
        final d = _rayCircleDistance(from, n, p.pos, 22);
        if (d != null && d < bestDist) {
          bestDist = d;
          bestP = p;
        }
      }
    }
    if (bestZ == null && bestP == null) return null;
    return (zombie: bestZ, player: bestP, point: from + n * bestDist);
  }

  double? _rayCircleDistance(Offset from, Offset dir, Offset center, double radius) {
    final oc = center - from;
    final t = oc.dx * dir.dx + oc.dy * dir.dy;
    if (t < 0) return null;
    final px = from.dx + dir.dx * t;
    final py = from.dy + dir.dy * t;
    final d2 = (center.dx - px) * (center.dx - px) + (center.dy - py) * (center.dy - py);
    if (d2 > radius * radius) return null;
    final offset = sqrt(max(0, radius * radius - d2));
    // A zombie whose body already overlaps the muzzle origin has its entry
    // point behind the ray start. That is still a hit at zero range, not a
    // miss: this is why point-blank shots used to pass through a biting
    // zombie.
    return max(0, t - offset);
  }

  double? _rayRectDistance(Offset from, Offset dir, Rect rect) {
    var tmin = double.negativeInfinity;
    var tmax = double.infinity;
    for (final axis in [0, 1]) {
      final o = axis == 0 ? from.dx : from.dy;
      final d = axis == 0 ? dir.dx : dir.dy;
      final minV = axis == 0 ? rect.left : rect.top;
      final maxV = axis == 0 ? rect.right : rect.bottom;
      if (d.abs() < 1e-6) {
        if (o < minV || o > maxV) return null;
      } else {
        var t1 = (minV - o) / d;
        var t2 = (maxV - o) / d;
        if (t1 > t2) {
          final tmp = t1;
          t1 = t2;
          t2 = tmp;
        }
        if (t1 > tmin) tmin = t1;
        if (t2 < tmax) tmax = t2;
        if (tmin > tmax) return null;
      }
    }
    if (tmax < 0) return null;
    return tmin >= 0 ? tmin : tmax;
  }

  Offset _moveWithWalls(Offset pos, Offset delta, double radius) {
    var p = pos;
    p = _clampToArena(p + Offset(delta.dx, 0), radius);
    if (_blocked(p, radius)) p = Offset(pos.dx, p.dy);
    p = _clampToArena(p + Offset(0, delta.dy), radius);
    if (_blocked(p, radius)) p = Offset(p.dx, pos.dy);
    return p;
  }

  Offset _clampToArena(Offset p, double radius) {
    return Offset(
      p.dx.clamp(radius, arena.width - radius),
      p.dy.clamp(radius, arena.height - radius),
    );
  }

  bool _blocked(Offset p, double radius) {
    for (final wall in arena.walls) {
      final nearestX = p.dx.clamp(wall.left, wall.right);
      final nearestY = p.dy.clamp(wall.top, wall.bottom);
      final dx = p.dx - nearestX;
      final dy = p.dy - nearestY;
      if (dx * dx + dy * dy < radius * radius) return true;
    }
    return false;
  }

  Offset _edgePosition() {
    for (var attempt = 0; attempt < 30; attempt++) {
      final side = _rng.nextInt(4);
      Offset p;
      switch (side) {
        case 0:
          p = Offset(80 + _rng.nextDouble() * (arena.width - 160), 96);
        case 1:
          p = Offset(80 + _rng.nextDouble() * (arena.width - 160), arena.height - 96);
        case 2:
          p = Offset(96, 80 + _rng.nextDouble() * (arena.height - 160));
        default:
          p = Offset(arena.width - 96, 80 + _rng.nextDouble() * (arena.height - 160));
      }
      if (state.players.values.every((pawn) => (pawn.pos - p).distance >= 280)) return p;
    }
    return Offset(arena.width * .5, 120);
  }

  void _spawnDroppedPickup(String weaponId, Offset pos, int ammo, int spare) {
    final id = _nextPickupId++;
    // A dropped weapon is a fresh find: keep its loaded rounds, but every
    // drop carries five spare magazines so it is never a dead pickup.
    final magazines = GameData.instance.weapons[weaponId]?.magazines ?? 5;
    var safe = _clampToArena(pos, 14);
    if (_blocked(safe, 10)) safe = _clampToArena(pos - Offset(0, 26), 14);
    state.pickups[id] = PickupState(
      id: id,
      kind: 'gun',
      weaponId: weaponId,
      pos: safe,
      ammo: ammo,
      spare: magazines,
      respawns: false,
    );
  }

  void _addEffect(Offset from, Offset to, Color color, double ttl) {
    state.effects.add(ShotEffect(from: from, to: to, color: color, ttl: ttl));
  }
}

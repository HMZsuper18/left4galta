import 'dart:ui';

import '../models/game_mode.dart';
import '../models/match_config.dart';
import 'arena.dart';

class InputState {
  const InputState({
    this.move = Offset.zero,
    this.aim = Offset.zero,
    this.shoot = false,
    this.shootPressed = false,
    this.reload = false,
    this.interact = false,
    this.interactPressed = false,
  });

  final Offset move;
  final Offset aim;
  final bool shoot;
  final bool shootPressed;
  final bool reload;
  final bool interact;
  final bool interactPressed;

  int get buttons {
    var b = 0;
    if (shoot) b |= 1;
    if (shootPressed) b |= 2;
    if (reload) b |= 4;
    if (interact) b |= 8;
    if (interactPressed) b |= 16;
    return b;
  }

  Map<String, dynamic> toJson(int id, int seq) => {
        't': 'i',
        'id': id,
        's': seq,
        'mx': _round(move.dx),
        'my': _round(move.dy),
        'ax': _round(aim.dx),
        'ay': _round(aim.dy),
        'b': buttons,
      };

  static double _round(double v) => v.isFinite ? (v * 1000).round() / 1000 : 0;

  static double _finite(num? value) {
    final v = value?.toDouble() ?? 0;
    return v.isFinite ? v : 0;
  }

  factory InputState.fromJson(Map<String, dynamic> json) {
    final b = (json['b'] as num?)?.toInt() ?? 0;
    return InputState(
      move: Offset(_finite(json['mx']), _finite(json['my'])),
      aim: Offset(_finite(json['ax']), _finite(json['ay'])),
      shoot: b & 1 != 0,
      shootPressed: b & 2 != 0,
      reload: b & 4 != 0,
      interact: b & 8 != 0,
      interactPressed: b & 16 != 0,
    );
  }
}

class PlayerMember {
  const PlayerMember({required this.peerId, required this.role});
  final int peerId;
  final String role;
}

class PlayerState {
  PlayerState({
    required this.id,
    required this.name,
    required this.team,
    required this.members,
    required this.pos,
    this.aim = const Offset(1, 0),
    this.maxHp = 100,
    this.hp = 100,
    this.downed = false,
    this.dead = false,
    this.downedT = 0,
    this.deadT = 0,
    this.gunId = 'pistol',
    this.ammo = 12,
    this.spare = 5,
    this.reloadT = 0,
    this.fireCd = 0,
    this.knifeCd = 0,
    this.molotov = false,
    this.reviveProgress = 0,
    this.huggedBy = -1,
    this.gasT = 0,
    this.pinT = 0,
    this.hurtT = 0,
    this.knock = Offset.zero,
    this.lastAttackerPeer = -1,
    this.lastAttackerTeam = -1,
  });

  final int id;
  final String name;
  final int team;
  final List<PlayerMember> members;
  Offset pos;
  Offset aim;
  double maxHp;
  double hp;
  bool downed;
  bool dead;
  double downedT;
  double deadT;
  String gunId;
  int ammo;
  int spare;
  double reloadT;
  double fireCd;
  double knifeCd;
  bool molotov;
  double reviveProgress;
  int huggedBy;
  double gasT;
  double pinT;

  /// Short mercy window after zombie damage, so a ring of zombies cannot
  /// delete a player in one second. Not sent over the wire: the host owns it.
  double hurtT;
  Offset knock;
  int lastAttackerPeer;
  int lastAttackerTeam;

  bool get alive => !dead;
  bool get combatReady => !dead && !downed && huggedBy < 0;
  bool hasPeer(int peerId) => members.any((m) => m.peerId == peerId);
  String roleFor(int peerId) => members.firstWhere((m) => m.peerId == peerId, orElse: () => const PlayerMember(peerId: -1, role: '')).role;
  int peerForRole(String role) => members.firstWhere((m) => m.role == role, orElse: () => const PlayerMember(peerId: -1, role: '')).peerId;
  int get firstPeer => members.isEmpty ? -1 : members.first.peerId;

  Map<String, dynamic> toSnapshot() => {
        'id': id,
        'n': name,
        'tm': team,
        'x': _r(pos.dx),
        'y': _r(pos.dy),
        'ax': _r(aim.dx),
        'ay': _r(aim.dy),
        'hp': _r(hp),
        'mhp': _r(maxHp),
        'dn': downed ? 1 : 0,
        'dd': dead ? 1 : 0,
        'dt': _r(downedT),
        'ddt': _r(deadT),
        'g': gunId,
        'am': ammo,
        'sp': spare,
        'rl': _r(reloadT),
        'mo': molotov ? 1 : 0,
        'rv': _r(reviveProgress),
        'hu': huggedBy,
        'ga': _r(gasT),
        'pi': _r(pinT),
      };

  void applySnapshot(Map<String, dynamic> json) {
    pos = Offset((json['x'] as num).toDouble(), (json['y'] as num).toDouble());
    aim = Offset((json['ax'] as num?)?.toDouble() ?? aim.dx, (json['ay'] as num?)?.toDouble() ?? aim.dy);
    hp = (json['hp'] as num).toDouble();
    maxHp = (json['mhp'] as num?)?.toDouble() ?? maxHp;
    downed = (json['dn'] as num?)?.toInt() == 1;
    dead = (json['dd'] as num?)?.toInt() == 1;
    downedT = (json['dt'] as num?)?.toDouble() ?? 0;
    deadT = (json['ddt'] as num?)?.toDouble() ?? 0;
    gunId = json['g'] as String? ?? 'pistol';
    ammo = (json['am'] as num?)?.toInt() ?? 0;
    spare = (json['sp'] as num?)?.toInt() ?? 0;
    reloadT = (json['rl'] as num?)?.toDouble() ?? 0;
    molotov = (json['mo'] as num?)?.toInt() == 1;
    reviveProgress = (json['rv'] as num?)?.toDouble() ?? 0;
    huggedBy = (json['hu'] as num?)?.toInt() ?? -1;
    gasT = (json['ga'] as num?)?.toDouble() ?? 0;
    pinT = (json['pi'] as num?)?.toDouble() ?? 0;
  }

  static double _r(double v) => v.isFinite ? (v * 100).round() / 100 : 0;
}

class ZombieState {
  ZombieState({
    required this.zid,
    required this.dataId,
    required this.pos,
    required this.hp,
    required this.maxHp,
    required this.tier,
    required this.wave,
    this.rotation = 0,
    this.cooldown = 0,
    this.grabbedPawn = -1,
    this.slow = 1,
    this.abilityT = 0,
    this.attackT = 0,
  });

  final int zid;
  final String dataId;
  Offset pos;
  double hp;
  final double maxHp;
  final int tier;
  final int wave;
  double rotation;
  /// Host-only wall-follow side: 0 = none, 1/-1 = keep sliding that way.
  int wallSide = 0;
  double cooldown;
  int grabbedPawn;
  double slow;
  double abilityT;
  /// Local-only hit flash timer. Visual feedback, never sent in a snapshot.
  double hitT = 0;

  /// Attack lunge timer, so every client can play the bite/claw motion.
  static const double attackAnim = .3;
  double attackT;

  Map<String, dynamic> toSnapshot() => {
        'id': zid,
        'k': dataId,
        'x': _r(pos.dx),
        'y': _r(pos.dy),
        'r': _r(rotation),
        'hp': _r(hp),
        'mhp': _r(maxHp),
        if (attackT > 0) 'at': _r(attackT),
      };

  static ZombieState fromSnapshot(Map<String, dynamic> json) => ZombieState(
        zid: (json['id'] as num).toInt(),
        dataId: json['k'] as String,
        pos: Offset((json['x'] as num).toDouble(), (json['y'] as num).toDouble()),
        hp: (json['hp'] as num).toDouble(),
        maxHp: (json['mhp'] as num).toDouble(),
        tier: 1,
        wave: 1,
        rotation: (json['r'] as num?)?.toDouble() ?? 0,
        attackT: (json['at'] as num?)?.toDouble() ?? 0,
      );

  static double _r(double v) => v.isFinite ? (v * 100).round() / 100 : 0;
}

class PickupState {
  PickupState({
    required this.id,
    required this.kind,
    required this.weaponId,
    required this.pos,
    this.ammo = -1,
    this.spare = -1,
    this.respawnT = 0,
    this.visible = true,
    this.respawns = true,
  });

  final int id;
  final String kind;
  final String weaponId;
  final Offset pos;
  int ammo;
  int spare;
  double respawnT;
  bool visible;

  /// Map spawns come back after a while. A weapon dropped by a player does
  /// not: it stays where it fell until somebody picks it up.
  bool respawns;

  Map<String, dynamic> toSnapshot() => {
        'id': id,
        'k': kind,
        'w': weaponId,
        'x': _r(pos.dx),
        'y': _r(pos.dy),
        'am': ammo,
        'sp': spare,
        'r': _r(respawnT),
        'v': visible ? 1 : 0,
        'rs': respawns ? 1 : 0,
      };

  static PickupState fromSnapshot(Map<String, dynamic> json) => PickupState(
        id: (json['id'] as num).toInt(),
        kind: json['k'] as String,
        weaponId: json['w'] as String? ?? '',
        pos: Offset((json['x'] as num).toDouble(), (json['y'] as num).toDouble()),
        ammo: (json['am'] as num?)?.toInt() ?? -1,
        spare: (json['sp'] as num?)?.toInt() ?? -1,
        respawnT: (json['r'] as num?)?.toDouble() ?? 0,
        visible: (json['v'] as num?)?.toInt() != 0,
        respawns: (json['rs'] as num?)?.toInt() != 0,
      );

  static double _r(double v) => v.isFinite ? (v * 100).round() / 100 : 0;
}

class ShotEffect {
  ShotEffect({
    required this.from,
    required this.to,
    required this.color,
    required this.ttl,
  });

  final Offset from;
  final Offset to;
  final Color color;
  double ttl;

  Map<String, dynamic> toJson() => {
        'x1': from.dx,
        'y1': from.dy,
        'x2': to.dx,
        'y2': to.dy,
        'c': color.toARGB32(),
        'ttl': ttl,
      };

  factory ShotEffect.fromJson(Map<String, dynamic> json) => ShotEffect(
        from: Offset((json['x1'] as num).toDouble(), (json['y1'] as num).toDouble()),
        to: Offset((json['x2'] as num).toDouble(), (json['y2'] as num).toDouble()),
        color: Color((json['c'] as num).toInt()),
        ttl: (json['ttl'] as num?)?.toDouble() ?? .08,
      );
}

class HazardState {
  HazardState({
    required this.id,
    required this.pos,
    this.radius = 90,
    this.ttl = 4,
    this.damageT = 0,
  });

  final int id;
  final Offset pos;
  final double radius;
  double ttl;
  double damageT;

  Map<String, dynamic> toSnapshot() => {
        'id': id,
        'x': pos.dx,
        'y': pos.dy,
        'r': radius,
        'ttl': ttl,
      };

  static HazardState fromSnapshot(Map<String, dynamic> json) => HazardState(
        id: (json['id'] as num).toInt(),
        pos: Offset((json['x'] as num).toDouble(), (json['y'] as num).toDouble()),
        radius: (json['r'] as num?)?.toDouble() ?? 90,
        ttl: (json['ttl'] as num?)?.toDouble() ?? 4,
      );
}

class MatchState {
  MatchState({
    required this.config,
    required this.arena,
    required this.players,
    required this.zombies,
    required this.pickups,
    required this.hazards,
    List<ShotEffect> effects = const [],
    this.matchType = 'none',
    this.matchLimit = 0,
    this.elapsed = 0,
    this.scoreA = 0,
    this.scoreB = 0,
    this.ended = false,
    this.resultText = '',
    this.scoreLine = '',
    this.wave = 1,
    this.tier = 1,
    this.spawnT = 12,
    this.tick = 0,
    this.localId = 1,
    this.isHost = true,
    this.levelTitle = '',
    this.levelIndex = 0,
    this.levelChapter = 0,
    this.objectiveType = '',
    this.objectiveText = '',
    this.objectiveProgress = 0,
    this.objectiveTarget = 0,
    this.objectiveTime = 0,
    this.objectiveMaxTime = 0,
    this.objectiveActive = false,
    this.levelComplete = false,
    this.levelFailed = false,
    this.escapeChoicePending = false,
    this.hostPaused = false,
    this.escapeSide = '',
    this.generatorHp = 0,
    this.generatorMaxHp = 0,
    this.generatorAlive = false,
    this.bossHp = 0,
    this.bossMaxHp = 0,
    this.bossId = -1,
    this.objectivePos = Offset.zero,
    this.objectiveRadius = 0,
  }) : effects = List.of(effects);

  final MatchConfig config;
  final ArenaMap arena;
  final Map<int, PlayerState> players;
  final Map<int, ZombieState> zombies;
  final Map<int, PickupState> pickups;
  final Map<int, HazardState> hazards;
  List<ShotEffect> effects;
  String matchType;
  int matchLimit;
  double elapsed;
  int scoreA;
  int scoreB;
  bool ended;
  String resultText;
  String scoreLine;
  int wave;
  int tier;
  double spawnT;
  int tick;
  int localId;
  bool isHost;
  String levelTitle;
  int levelIndex;
  int levelChapter;
  String objectiveType;
  String objectiveText;
  int objectiveProgress;
  int objectiveTarget;
  double objectiveTime;
  double objectiveMaxTime;
  bool objectiveActive;
  bool levelComplete;
  bool levelFailed;
  bool escapeChoicePending;

  /// Host paused the match; guests show a banner instead of a frozen frame.
  bool hostPaused;
  String escapeSide;
  double generatorHp;
  double generatorMaxHp;
  bool generatorAlive;
  double bossHp;
  double bossMaxHp;
  int bossId;
  Offset objectivePos;
  double objectiveRadius;

  PlayerState? get localPlayer => players[localId];
  GameMode get mode => config.mode;
  bool get isPvp => config.mode.isPvp;

  String get scoreText {
    if (!isPvp) return 'الموجة $wave';
    final remaining = (matchLimit - elapsed).clamp(0, 999999).ceil();
    if (matchType == 'time') {
      final mm = (remaining ~/ 60).toString().padLeft(2, '0');
      final ss = (remaining % 60).toString().padLeft(2, '0');
      return '$scoreA - $scoreB  •  $mm:$ss';
    }
    return '$scoreA - $scoreB  •  $matchLimit';
  }

  bool get isStoryLevel => levelIndex > 0;

  bool get hasBoss => bossMaxHp > 0 && bossHp > 0;

  String get objectiveHudText {
    switch (objectiveType) {
      case 'kill':
        return 'اقتل $objectiveTarget • $objectiveProgress/$objectiveTarget';
      case 'collect':
        return 'اجمع $objectiveTarget • $objectiveProgress/$objectiveTarget';
      case 'survive':
        return 'اصمد $objectiveTarget موجات • $objectiveProgress/$objectiveTarget';
      case 'reach':
        final local = localPlayer;
        final dist = local == null ? 0 : (local.pos - objectivePos).distance.round();
        return 'المخرج $distم • $objectiveProgress/$objectiveTarget ث';
      case 'defend':
        return 'دافع • $objectiveProgress/$objectiveTarget ث • المولد ${generatorHp.round()}';
      case 'boss':
        return 'بوستر امبوستر • ${bossHp.round()}';
      case 'escape':
        return escapeChoicePending ? 'اختار الطريق' : (escapeSide == 'right' ? 'اقتل بوستر امبوستر' : 'اهرب');
      default:
        return objectiveText;
    }
  }

  String get teamText {
    final team = localPlayer?.team ?? 0;
    final members = players.values.where((p) => p.team == team).toList();
    if (isPvp) return team == 0 ? 'فريق أ' : 'فريق ب';
    return members.map((p) {
      if (p.dead) return '${p.name}: ميت';
      if (p.downed) return '${p.name}: ساقط';
      return '${p.name}: ${p.hp.round()}';
    }).join('  |  ');
  }

  Map<String, dynamic> toSnapshot() => {
        'tick': tick,
        'pz': hostPaused ? 1 : 0,
        'players': players.values.map((p) => p.toSnapshot()).toList(),
        'zombies': zombies.values.map((z) => z.toSnapshot()).toList(),
        'pickups': pickups.values.map((p) => p.toSnapshot()).toList(),
        'hazards': hazards.values.map((h) => h.toSnapshot()).toList(),
        'effects': effects.map((e) => e.toJson()).toList(),
        'match': {
          'type': matchType,
          'limit': matchLimit,
          'elapsed': elapsed,
          'a': scoreA,
          'b': scoreB,
          'ended': ended,
          'result': resultText,
          'score': scoreLine,
        },
        'wave': wave,
        'tier': tier,
        'spawn': spawnT,
        'objective': {
          'level': levelIndex,
          'chapter': levelChapter,
          'title': levelTitle,
          'type': objectiveType,
          'text': objectiveText,
          'progress': objectiveProgress,
          'target': objectiveTarget,
          'time': objectiveTime,
          'maxTime': objectiveMaxTime,
          'active': objectiveActive,
          'complete': levelComplete,
          'failed': levelFailed,
          'escapePending': escapeChoicePending,
          'escapeSide': escapeSide,
          'genHp': generatorHp,
          'genMax': generatorMaxHp,
          'genAlive': generatorAlive,
          'bossHp': bossHp,
          'bossMax': bossMaxHp,
          'bossId': bossId,
          'px': objectivePos.dx,
          'py': objectivePos.dy,
          'pr': objectiveRadius,
        },
      };

  void applySnapshot(Map<String, dynamic> json) {
    tick = (json['tick'] as num?)?.toInt() ?? tick;
    hostPaused = (json['pz'] as num?)?.toInt() == 1;
    for (final item in (json['players'] as List? ?? const [])) {
      final map = (item as Map).cast<String, dynamic>();
      final id = (map['id'] as num).toInt();
      final existing = players[id];
      if (existing != null) {
        existing.applySnapshot(map);
      }
    }
    zombies.clear();
    for (final item in (json['zombies'] as List? ?? const [])) {
      final z = ZombieState.fromSnapshot((item as Map).cast<String, dynamic>());
      zombies[z.zid] = z;
    }
    pickups.clear();
    for (final item in (json['pickups'] as List? ?? const [])) {
      final p = PickupState.fromSnapshot((item as Map).cast<String, dynamic>());
      pickups[p.id] = p;
    }
    hazards.clear();
    for (final item in (json['hazards'] as List? ?? const [])) {
      final h = HazardState.fromSnapshot((item as Map).cast<String, dynamic>());
      hazards[h.id] = h;
    }
    effects = (json['effects'] as List? ?? const [])
        .map((e) => ShotEffect.fromJson((e as Map).cast<String, dynamic>()))
        .toList();
    final match = (json['match'] as Map?)?.cast<String, dynamic>();
    if (match != null) {
      matchType = match['type'] as String? ?? matchType;
      matchLimit = (match['limit'] as num?)?.toInt() ?? matchLimit;
      elapsed = (match['elapsed'] as num?)?.toDouble() ?? elapsed;
      scoreA = (match['a'] as num?)?.toInt() ?? scoreA;
      scoreB = (match['b'] as num?)?.toInt() ?? scoreB;
      ended = match['ended'] as bool? ?? ended;
      resultText = match['result'] as String? ?? resultText;
      scoreLine = match['score'] as String? ?? scoreLine;
    }
    wave = (json['wave'] as num?)?.toInt() ?? wave;
    tier = (json['tier'] as num?)?.toInt() ?? tier;
    spawnT = (json['spawn'] as num?)?.toDouble() ?? spawnT;
    final obj = (json['objective'] as Map?)?.cast<String, dynamic>();
    if (obj != null) {
      levelIndex = (obj['level'] as num?)?.toInt() ?? levelIndex;
      levelChapter = (obj['chapter'] as num?)?.toInt() ?? levelChapter;
      levelTitle = obj['title'] as String? ?? levelTitle;
      objectiveType = obj['type'] as String? ?? objectiveType;
      objectiveText = obj['text'] as String? ?? objectiveText;
      objectiveProgress = (obj['progress'] as num?)?.toInt() ?? objectiveProgress;
      objectiveTarget = (obj['target'] as num?)?.toInt() ?? objectiveTarget;
      objectiveTime = (obj['time'] as num?)?.toDouble() ?? objectiveTime;
      objectiveMaxTime = (obj['maxTime'] as num?)?.toDouble() ?? objectiveMaxTime;
      objectiveActive = obj['active'] as bool? ?? objectiveActive;
      levelComplete = obj['complete'] as bool? ?? levelComplete;
      levelFailed = obj['failed'] as bool? ?? levelFailed;
      escapeChoicePending = obj['escapePending'] as bool? ?? escapeChoicePending;
      escapeSide = obj['escapeSide'] as String? ?? escapeSide;
      generatorHp = (obj['genHp'] as num?)?.toDouble() ?? generatorHp;
      generatorMaxHp = (obj['genMax'] as num?)?.toDouble() ?? generatorMaxHp;
      generatorAlive = obj['genAlive'] as bool? ?? generatorAlive;
      bossHp = (obj['bossHp'] as num?)?.toDouble() ?? bossHp;
      bossMaxHp = (obj['bossMax'] as num?)?.toDouble() ?? bossMaxHp;
      bossId = (obj['bossId'] as num?)?.toInt() ?? bossId;
      objectivePos = Offset((obj['px'] as num?)?.toDouble() ?? objectivePos.dx, (obj['py'] as num?)?.toDouble() ?? objectivePos.dy);
      objectiveRadius = (obj['pr'] as num?)?.toDouble() ?? objectiveRadius;
    }
  }
}

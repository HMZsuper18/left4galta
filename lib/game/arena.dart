import 'dart:math';
import 'dart:ui';

class PickupSpawn {
  const PickupSpawn({
    required this.id,
    required this.kind,
    required this.weapon,
    required this.pos,
  });

  final int id;
  final String kind;
  final String weapon;
  final Offset pos;
}

class ArenaMap {
  const ArenaMap({
    required this.seed,
    required this.width,
    required this.height,
    required this.walls,
    required this.spawns,
    required this.pickups,
  });

  final int seed;
  final double width;
  final double height;
  final List<Rect> walls;
  final List<Offset> spawns;
  final List<PickupSpawn> pickups;
}

class ArenaGenerator {
  static const tile = 64.0;
  static const width = 1920.0;
  static const height = 1152.0;
  static const minSpawnDist = 384.0;
  static const wallClear = 44.0;
  static const pickupClear = 58.0;
  static const gunIds = ['ak47', 'awm', 'rpg7', 'shotgun', 'minigun', 'mp5', 'mp40'];

  static ArenaMap generate({
    required int seed,
    required String mode,
    required int pawnCount,
    required bool pvp,
  }) {
    final rng = Random(seed);
    if (!pvp) return _coop(rng, pawnCount, seed);

    final walls = <Rect>[
      Rect.fromLTWH(0, 0, width, tile),
      Rect.fromLTWH(0, height - tile, width, tile),
      Rect.fromLTWH(0, 0, tile, height),
      Rect.fromLTWH(width - tile, 0, tile, height),
    ];
    final leftBases = mode == 'pvp1v1'
        ? [const Offset(235, 576)]
        : [const Offset(235, 330), const Offset(235, 822)];
    final allBases = <Offset>[];
    for (final b in leftBases) {
      allBases.add(b);
      allBases.add(Offset(width - b.dx, b.dy));
    }
    final clears = [
      Rect.fromLTWH(120, 150, 380, 852),
      Rect.fromLTWH(width - 500, 150, 380, 852),
    ];
    for (var i = 0; i < 9; i++) {
      for (var attempt = 0; attempt < 24; attempt++) {
        final w = 96 + rng.nextDouble() * 154;
        final h = 96 + rng.nextDouble() * 114;
        final x = 420 + rng.nextDouble() * (880 - 420 - w);
        final y = 150 + rng.nextDouble() * (height - 150 - h - 150);
        final r = Rect.fromLTWH(x, y, w, h);
        if (clears.any((c) => c.inflate(80).overlaps(r))) continue;
        walls.add(r);
        walls.add(Rect.fromLTWH(width - x - w, y, w, h));
        break;
      }
    }

    final spawns = <Offset>[];
    for (final b in allBases) {
      var chosen = b;
      for (var attempt = 0; attempt < 30; attempt++) {
        final cand = b + Offset(rng.nextDouble() * 68 - 34, rng.nextDouble() * 68 - 34);
        if (_pointClear(cand, walls, 46) && _spawnFar(cand, spawns)) {
          chosen = cand;
          break;
        }
      }
      if (!_pointClear(chosen, walls, 46)) chosen = b;
      spawns.add(chosen);
    }

    final sidePickups = <({String kind, String weapon, Offset pos})>[];
    for (var i = 0; i < 3; i++) {
      sidePickups.add((
        kind: 'gun',
        weapon: gunIds[rng.nextInt(gunIds.length)],
        pos: _pickupPos(rng, walls, spawns, sidePickups),
      ));
    }
    sidePickups.add((
      kind: 'molotov',
      weapon: '',
      pos: _pickupPos(rng, walls, spawns, sidePickups),
    ));
    final pickups = <PickupSpawn>[];
    var pickupId = 0;
    for (final item in sidePickups) {
      pickups.add(PickupSpawn(id: pickupId++, kind: item.kind, weapon: item.weapon, pos: item.pos));
      pickups.add(PickupSpawn(
        id: pickupId++,
        kind: item.kind,
        weapon: item.weapon,
        pos: Offset(width - item.pos.dx, height - item.pos.dy),
      ));
    }
    return ArenaMap(seed: seed, width: width, height: height, walls: walls, spawns: spawns, pickups: pickups);
  }

  static ArenaMap _coop(Random rng, int pawnCount, int seed) {
    final walls = <Rect>[
      Rect.fromLTWH(0, 0, width, tile),
      Rect.fromLTWH(0, height - tile, width, tile),
      Rect.fromLTWH(0, 0, tile, height),
      Rect.fromLTWH(width - tile, 0, tile, height),
      Rect.fromLTWH(760, 180, 400, 96),
      Rect.fromLTWH(760, height - 276, 400, 96),
    ];
    final spawns = pawnCount <= 1
        ? [const Offset(960, 576)]
        : [
            const Offset(470, 576),
            const Offset(820, 390),
            const Offset(820, 762),
            const Offset(1120, 576),
          ];
    const ids = ['ak47', 'awm', 'rpg7', 'shotgun', 'minigun', 'mp5', 'mp40', 'pistol'];
    // Spread around the arena. The old row at y=576 ran through the solo spawn
    // at (960,576), so the player started standing on a line of nine guns.
    const spots = [
      Offset(360, 300),
      Offset(1560, 300),
      Offset(360, 680),
      Offset(1560, 680),
      Offset(960, 420),
      Offset(960, 680),
      Offset(600, 420),
      Offset(1320, 680),
    ];
    final pickups = <PickupSpawn>[];
    for (var i = 0; i < ids.length; i++) {
      pickups.add(PickupSpawn(
        id: i,
        kind: 'gun',
        weapon: ids[i],
        pos: spots[i],
      ));
    }
    pickups.add(const PickupSpawn(
      id: 8,
      kind: 'molotov',
      weapon: '',
      pos: Offset(600, 680),
    ));
    return ArenaMap(seed: seed, width: width, height: height, walls: walls, spawns: spawns, pickups: pickups);
  }

  static Offset _pickupPos(Random rng, List<Rect> walls, List<Offset> spawns, List<({String kind, String weapon, Offset pos})> existing) {
    for (var attempt = 0; attempt < 40; attempt++) {
      final p = Offset(360 + rng.nextDouble() * 540, 170 + rng.nextDouble() * (height - 340));
      if (!_pointClear(p, walls, pickupClear)) continue;
      if (spawns.any((s) => (s - p).distance < 100)) continue;
      if (existing.any((e) => (e.pos - p).distance < 90)) continue;
      return p;
    }
    return const Offset(620, 576);
  }

  static bool _pointClear(Offset p, List<Rect> walls, double margin) {
    return !walls.any((r) => r.inflate(margin).contains(p));
  }

  static bool _spawnFar(Offset p, List<Offset> spawns) {
    return spawns.every((s) => (s - p).distance >= minSpawnDist);
  }
}

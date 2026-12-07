import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:left4galta/game/arena.dart';
import 'package:left4galta/game/match_state.dart';
import 'package:left4galta/game/simulation.dart';
import 'package:left4galta/models/game_mode.dart';
import 'package:left4galta/models/match_config.dart';
import 'package:left4galta/models/story_level.dart';
import 'package:left4galta/models/weapon_data.dart';
import 'package:left4galta/models/zombie_data.dart';
import 'package:left4galta/services/game_data.dart';
import 'package:left4galta/services/story_levels.dart';

void loadData() {
  final weapons = jsonDecode(File('assets/data/weapons.json').readAsStringSync()) as List;
  for (final item in weapons) {
    final weapon = WeaponData.fromJson((item as Map).cast<String, dynamic>());
    GameData.instance.weapons[weapon.id] = weapon;
  }
  final zombies = jsonDecode(File('assets/data/zombies.json').readAsStringSync()) as List;
  for (final item in zombies) {
    final zombie = ZombieData.fromJson((item as Map).cast<String, dynamic>());
    GameData.instance.zombies[zombie.id] = zombie;
  }
}

MatchConfig configFor(GameMode mode, int level, {int players = 2}) {
  final story = StoryLevels.byIndex(mode, level)!;
  final assignments = [
    for (var i = 0; i < players; i++)
      MatchAssignment(
        id: i + 1,
        team: 0,
        name: 'P${i + 1}',
        members: [
          {'peer': i + 1, 'role': 'full'},
        ],
      ),
  ];
  return MatchConfig(
    mode: mode,
    solo: true,
    seed: story.seed,
    roomCode: '1234',
    matchType: 'none',
    matchLimit: 0,
    players: const [],
    assignments: assignments,
    hostId: 1,
    level: level,
  );
}

GameSimulation build(GameMode mode, int level, {int players = 2}) {
  final config = configFor(mode, level, players: players);
  final arena = ArenaGenerator.generate(
    seed: config.seed,
    mode: config.mode.wire,
    pawnCount: config.assignments.length,
    pvp: false,
  );
  return GameSimulation(config: config, arena: arena, localId: 1);
}

void keepAlive(GameSimulation sim) {
  for (final p in sim.state.players.values) {
    if (p.dead || p.downed) {
      p.dead = false;
      p.downed = false;
      p.deadT = 0;
      p.downedT = 0;
    }
    p.hp = p.maxHp;
  }
  if (sim.state.objectiveType == 'defend') {
    sim.state.generatorHp = sim.state.generatorMaxHp;
  }
}

void advanceEscapeWaves(GameSimulation sim) {
  for (var i = 0; i < 9000 && !sim.state.escapeChoicePending && !sim.state.ended; i++) {
    keepAlive(sim);
    sim.state.zombies.clear();
    sim.update(1 / 30);
  }
}

void main() {
  setUpAll(loadData);

  test('both campaigns have 50 levels and mixed objectives', () {
    for (final mode in [GameMode.story2, GameMode.story4]) {
      final levels = StoryLevels.forMode(mode);
      expect(levels.length, 50);
      expect(levels.first.index, 1);
      expect(levels.last.index, 50);
      expect(levels.last.objective, StoryObjective.escape);
      final kinds = levels.map((l) => l.objective).toSet();
      expect(kinds.length, greaterThanOrEqualTo(5));
    }
  });

  test('survive level completes after its waves', () {
    final sim = build(GameMode.story2, 1);
    for (var i = 0; i < 4000 && !sim.state.ended; i++) {
      keepAlive(sim);
      sim.state.zombies.clear();
      sim.update(1 / 30);
    }
    expect(sim.state.levelIndex, 1);
    expect(sim.state.levelComplete, isTrue);
  });

  test('kill level completes after the quota', () {
    final sim = build(GameMode.story2, 2);
    final p = sim.state.players[1]!;
    p.pos = Offset(sim.arena.width / 2, sim.arena.height / 2);
    p.gunId = 'minigun';
    p.ammo = 999;
    p.spare = 999;
    for (var i = 0; i < 8000 && !sim.state.ended; i++) {
      keepAlive(sim);
      ZombieState? nearest;
      var best = double.infinity;
      for (final z in sim.state.zombies.values) {
        final d = (z.pos - p.pos).distance;
        if (d < best) {
          best = d;
          nearest = z;
        }
      }
      final aim = nearest == null ? const Offset(1, 0) : (nearest.pos - p.pos);
      sim.setInput(1, InputState(aim: aim, shoot: true));
      sim.update(1 / 30);
    }
    expect(sim.state.levelComplete, isTrue, reason: 'progress=${sim.state.objectiveProgress} target=${sim.state.objectiveTarget}');
  });

  test('collect level completes after collecting supplies', () {
    final sim = build(GameMode.story2, 3);
    for (var i = 0; i < 9000 && !sim.state.ended; i++) {
      keepAlive(sim);
      final p = sim.state.players[1]!;
      PickupState? supply;
      for (final s in sim.state.pickups.values) {
        if (s.kind == 'supply' && s.visible) {
          supply = s;
          break;
        }
      }
      if (supply != null) {
        p.pos = supply.pos;
        sim.setInput(1, const InputState(interactPressed: true));
      } else {
        sim.setInput(1, const InputState());
      }
      sim.update(1 / 30);
    }
    expect(sim.state.levelComplete, isTrue, reason: 'progress=${sim.state.objectiveProgress} target=${sim.state.objectiveTarget}');
  });

  test('reach level completes while holding the exit', () {
    final sim = build(GameMode.story2, 5);
    final p = sim.state.players[1]!;
    for (var i = 0; i < 4000 && !sim.state.ended; i++) {
      keepAlive(sim);
      p.pos = sim.state.objectivePos;
      sim.update(1 / 30);
    }
    expect(sim.state.levelComplete, isTrue);
  });

  test('defend level completes while the generator survives', () {
    final sim = build(GameMode.story2, 6);
    final steps = (sim.state.objectiveTarget * 30) + 900;
    for (var i = 0; i < steps && !sim.state.ended; i++) {
      keepAlive(sim);
      sim.update(1 / 30);
    }
    expect(sim.state.levelComplete, isTrue);
  });

  test('escape left fails with retryable result', () {
    final sim = build(GameMode.story2, 50);
    advanceEscapeWaves(sim);
    expect(sim.state.escapeChoicePending, isTrue);
    sim.chooseEscape('left');
    expect(sim.state.ended, isTrue);
    expect(sim.state.levelFailed, isTrue);
    expect(sim.state.resultText, isNotEmpty);
  });

  test('escape right spawns and kills Boaster Imboaster', () {
    final sim = build(GameMode.story2, 50);
    advanceEscapeWaves(sim);
    expect(sim.state.escapeChoicePending, isTrue);
    sim.chooseEscape('right');
    expect(sim.state.bossId, greaterThan(0));
    sim.state.zombies.removeWhere((id, z) => id != sim.state.bossId);
    final boss = sim.state.zombies[sim.state.bossId]!;
    final p = sim.state.players[1]!;
    boss.pos = Offset(sim.arena.width / 2, sim.arena.height / 2);
    p.pos = boss.pos + const Offset(60, 0);
    p.aim = const Offset(-1, 0);
    p.gunId = 'ak47';
    p.ammo = 999;
    p.spare = 999;
    boss.hp = 1;
    for (var i = 0; i < 180 && !sim.state.ended; i++) {
      keepAlive(sim);
      sim.setInput(1, const InputState(aim: Offset(-1, 0), shoot: true, shootPressed: true));
      sim.update(1 / 30);
    }
    expect(sim.state.levelComplete, isTrue);
    expect(sim.state.levelIndex, 50);
  });
}

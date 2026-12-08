// Regression cover for the game-feel pass (controls, reload, pickups).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:left4galta/game/arena.dart';
import 'package:left4galta/game/match_state.dart';
import 'package:left4galta/game/simulation.dart';
import 'package:left4galta/models/game_mode.dart';
import 'package:left4galta/models/match_config.dart';
import 'package:left4galta/models/weapon_data.dart';
import 'package:left4galta/models/zombie_data.dart';
import 'package:left4galta/services/game_data.dart';
import 'package:left4galta/services/story_levels.dart';

void loadData() {
  final weapons =
      jsonDecode(File('assets/data/weapons.json').readAsStringSync()) as List;
  for (final item in weapons) {
    final weapon = WeaponData.fromJson((item as Map).cast<String, dynamic>());
    GameData.instance.weapons[weapon.id] = weapon;
  }
  final zombies =
      jsonDecode(File('assets/data/zombies.json').readAsStringSync()) as List;
  for (final item in zombies) {
    final zombie = ZombieData.fromJson((item as Map).cast<String, dynamic>());
    GameData.instance.zombies[zombie.id] = zombie;
  }
}

MatchConfig configFor() {
  final story = StoryLevels.byIndex(GameMode.story2, 1)!;
  return MatchConfig(
    mode: GameMode.story2,
    solo: true,
    seed: story.seed,
    roomCode: '1234',
    matchType: 'none',
    matchLimit: 0,
    players: const [],
    assignments: [
      MatchAssignment(
        id: 1,
        team: 0,
        name: 'P1',
        members: const [
          {'peer': 1, 'role': 'full'},
        ],
      ),
    ],
    hostId: 1,
    level: 1,
  );
}

GameSimulation build() {
  final config = configFor();
  final arena = ArenaGenerator.generate(
    seed: config.seed,
    mode: config.mode.wire,
    pawnCount: config.assignments.length,
    pvp: false,
  );
  return GameSimulation(config: config, arena: arena, localId: 1);
}

void main() {
  setUpAll(loadData);

  test('a held trigger auto-reloads an empty magazine', () {
    final sim = build();
    final p = sim.state.localPlayer!;
    p.gunId = 'ak47';
    p.ammo = 1;
    p.spare = 2;
    sim.setInput(
      1,
      const InputState(aim: Offset(1, 0), shoot: true, shootPressed: true),
    );
    sim.update(1 / 60);
    expect(p.ammo, 0);
    sim.update(1 / 60);
    expect(p.reloadT, greaterThan(0), reason: 'empty mag starts a reload');
    sim.setInput(1, const InputState(aim: Offset(1, 0)));
    for (var i = 0; i < 140; i++) {
      sim.update(1 / 60);
    }
    expect(p.ammo, 30);
    expect(p.spare, 1);
  });

  test('interacting with nothing never drops the equipped weapon', () {
    final sim = build();
    final p = sim.state.localPlayer!;
    p.gunId = 'ak47';
    p.ammo = 30;
    p.spare = 5;
    // Stand far from every pickup so the hand has no target.
    var spot = Offset(sim.arena.width / 2, sim.arena.height / 2);
    for (var i = 0; i < 400; i++) {
      final candidate = Offset(
        120 + (i % 20) * 80.0,
        120 + (i ~/ 20) * 56.0,
      );
      final free = sim.state.pickups.values
          .every((pickup) => (pickup.pos - candidate).distance > 220);
      if (free) {
        spot = candidate;
        break;
      }
    }
    p.pos = spot;
    sim.setInput(1, const InputState(interactPressed: true));
    sim.update(1 / 60);
    expect(p.gunId, 'ak47');
    expect(p.ammo, 30);
  });

  test('a dropped weapon keeps its ammo and never expires', () {
    final sim = build();
    final p = sim.state.localPlayer!;
    final target = sim.state.pickups.values
        .firstWhere((pickup) => pickup.kind == 'gun');
    p.pos = target.pos;
    p.gunId = 'ak47';
    p.ammo = 17;
    p.spare = 5;
    sim.setInput(1, const InputState(interactPressed: true));
    sim.update(1 / 60);
    final dropped = sim.state.pickups.values
        .where((pickup) => pickup.weaponId == 'ak47' && !pickup.respawns)
        .toList();
    expect(dropped, hasLength(1));
    expect(dropped.single.respawns, isFalse);
    sim.setInput(1, const InputState());
    for (var i = 0; i < 60 * 60; i++) {
      sim.update(1 / 60);
    }
    expect(sim.state.pickups.containsKey(dropped.single.id), isTrue);
    expect(sim.state.pickups[dropped.single.id]!.visible, isTrue);
  });
}

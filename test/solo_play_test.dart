import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:left4galta/game/arena.dart';
import 'package:left4galta/game/simulation.dart';
import 'package:left4galta/models/game_mode.dart';
import 'package:left4galta/models/match_config.dart';
import 'package:left4galta/models/room.dart';
import 'package:left4galta/models/weapon_data.dart';
import 'package:left4galta/models/zombie_data.dart';
import 'package:left4galta/services/game_data.dart';
import 'package:left4galta/services/lan_service.dart';
import 'package:left4galta/services/room_controller.dart';
import 'package:left4galta/services/story_levels.dart';
import 'package:left4galta/ui/screens/lobby_screen.dart';
import 'package:left4galta/ui/widgets/game_button.dart';
import 'package:provider/provider.dart';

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

RoomSnapshot roomWith(GameMode mode, int playerCount) {
  return RoomSnapshot(
    code: '1234',
    hostId: 1,
    mode: mode,
    solo: mode.isStory ? true : false,
    matchType: mode.isPvp ? 'time' : '',
    matchLimit: mode.isPvp ? 180 : 0,
    players: [
      for (var i = 0; i < playerCount; i++)
        RoomPlayer(id: i + 1, name: 'P${i + 1}', seat: i, pair: mode.isStory ? 0 : i ~/ 2, role: 'full', ready: true),
    ],
    level: mode.isStory ? 1 : 0,
  );
}

MatchConfig configFor(GameMode mode, int level, {int players = 1}) {
  final story = StoryLevels.byIndex(mode, level)!;
  return MatchConfig(
    mode: mode,
    solo: true,
    seed: story.seed,
    roomCode: '1234',
    matchType: 'none',
    matchLimit: 0,
    players: const [],
    assignments: [
      for (var i = 0; i < players; i++)
        MatchAssignment(
          id: i + 1,
          team: 0,
          name: 'P${i + 1}',
          members: [
            {'peer': i + 1, 'role': 'full'},
          ],
        ),
    ],
    hostId: 1,
    level: level,
  );
}

GameSimulation build(GameMode mode, int level, {int players = 1}) {
  final config = configFor(mode, level, players: players);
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

  group('lobby start gate', () {
    test('story campaign starts with a single phone', () {
      expect(startErrorFor(roomWith(GameMode.story2, 1), isHost: true), '');
      expect(startErrorFor(roomWith(GameMode.story4, 1), isHost: true), '');
    });

    test('story campaign still accepts a full squad', () {
      expect(startErrorFor(roomWith(GameMode.story2, 2), isHost: true), '');
      expect(startErrorFor(roomWith(GameMode.story4, 4), isHost: true), '');
    });

    test('story campaign rejects more players than the mode supports', () {
      expect(startErrorFor(roomWith(GameMode.story2, 3), isHost: true), isNotEmpty);
    });

    test('pvp still needs its exact head count', () {
      expect(startErrorFor(roomWith(GameMode.pvp1v1, 1), isHost: true), contains('انتظر'));
      expect(startErrorFor(roomWith(GameMode.pvp2v2, 2), isHost: true), contains('انتظر'));
      expect(startErrorFor(roomWith(GameMode.pvp1v1, 2), isHost: true), '');
      expect(startErrorFor(roomWith(GameMode.pvp2v2, 4), isHost: true), '');
    });

    testWidgets('lobby lets a solo story host start with one phone', (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final lan = LanService();
      final controller = RoomController(lan)..isHost = true;
      controller.room = roomWith(GameMode.story2, 1);

      await tester.pumpWidget(ChangeNotifierProvider<RoomController>.value(
        value: controller,
        child: const MaterialApp(home: LobbyScreen()),
      ));
      await tester.pump();

      expect(find.text('لاعب واحد — صعوبة معدّلة'), findsOneWidget);
      final start = tester.widget<GameButton>(find.widgetWithText(GameButton, 'ابدأ المباراة — فردي'));
      expect(start.onPressed, isNotNull);

      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    });
  });

  group('spawn budget', () {
    test('scales monotonically with the number of players', () {
      final counts = [for (final p in [1, 2, 3, 4]) build(GameMode.story2, 1, players: p).state.zombies.length];
      for (var i = 1; i < counts.length; i++) {
        expect(counts[i], greaterThanOrEqualTo(counts[i - 1]), reason: 'zombie count must not drop when a player joins');
      }
      expect(counts.first, lessThan(counts[1]), reason: 'a solo wave must be smaller than a 2-player wave');
    });

    test('solo wave is a real fight, not an empty level', () {
      final solo = build(GameMode.story2, 1, players: 1);
      expect(solo.state.zombies.length, greaterThanOrEqualTo(3));
      expect(solo.squadScale, lessThan(1.0));
    });
  });

  group('solo death', () {
    test('a lone player fails the level instead of hanging downed', () {
      final sim = build(GameMode.story2, 1, players: 1);
      expect(sim.state.ended, isFalse);
      sim.debugDamagePlayer(1, 999);
      expect(sim.state.ended, isTrue);
      expect(sim.state.levelFailed, isTrue);
      expect(sim.state.players[1]!.downed, isFalse);
    });

    test('co-op still lets a downed teammate be revived', () {
      final sim = build(GameMode.story2, 1, players: 2);
      sim.debugDamagePlayer(1, 999);
      expect(sim.state.players[1]!.downed, isTrue);
      expect(sim.state.ended, isFalse);
    });
  });
}

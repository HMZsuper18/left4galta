// Game-feel regression suite: simulation, weapons and snapshot ordering.
//
// Each test asserts the behaviour the game must have. On 60eb31d the tests
// marked reproduce a reported defect; the others are guard rails
// that already pass and must keep passing. No product code is changed here.
//
// Hermeticity: no fixed port, no LAN address. Snapshot tests use a fake host on
// 127.0.0.1 with an OS-chosen port.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:left4galta/game/arena.dart';
import 'package:left4galta/game/match_session.dart';
import 'package:left4galta/game/match_state.dart';
import 'package:left4galta/game/simulation.dart';
import 'package:left4galta/models/game_mode.dart';
import 'package:left4galta/models/match_config.dart';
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

GameSimulation simulation({int level = 1, int players = 1}) {
  final config = configFor(GameMode.story2, level, players: players);
  final sim = GameSimulation(
    config: config,
    arena: ArenaGenerator.generate(
      seed: config.seed,
      mode: config.mode.wire,
      pawnCount: config.assignments.length,
      pvp: false,
    ),
    localId: 1,
  );
  sim.state.zombies.clear();
  final player = sim.state.players[1]!;
  player.maxHp = 1e9;
  player.hp = 1e9;
  return sim;
}

Future<int> freeUdpPort() async {
  final socket = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = socket.port;
  socket.close();
  return port;
}

void main() {
  setUpAll(loadData);
  setUp(() => GameSimulation.debugInvincible = true);
  tearDown(() => GameSimulation.debugInvincible = false);
  TestWidgetsFlutterBinding.ensureInitialized();

  group('F3 aim authority', () {
    test('aim held rotates the pawn even while standing still', () {
      final sim = simulation();
      final player = sim.state.players[1]!;
      player.aim = const Offset(1, 0);

      sim.setInput(1, const InputState(aim: Offset(0, -1)));
      sim.update(1 / 60);

      expect(player.aim.dy, lessThan(-0.99), reason: 'held aim (0,-1) did not rotate the pawn: ${player.aim}');
    });

    test('aim released makes facing follow movement', () {
      final sim = simulation();
      final player = sim.state.players[1]!;
      player.aim = const Offset(0, -1);
      player.pos = const Offset(300, 300);

      sim.setInput(1, const InputState(move: Offset(1, 0)));
      sim.update(1 / 60);

      expect(player.aim.dx, greaterThan(0.99), reason: 'released aim did not fall back to movement facing: ${player.aim}');
    });

    test('facing does not snap back while the move stick is held', () {
      final sim = simulation();
      final player = sim.state.players[1]!;
      player.pos = const Offset(300, 300);

      sim.setInput(1, const InputState(move: Offset(0, 1)));
      sim.update(1 / 60);
      final first = player.aim;
      for (var i = 0; i < 10; i++) {
        sim.setInput(1, const InputState(move: Offset(0, 1)));
        sim.update(1 / 60);
      }
      expect(first.dy, greaterThan(0.99));
      expect(player.aim.dy, greaterThan(0.99), reason: 'facing snapped back to ${player.aim} after 10 frames of moving down');
    });

    test('guest local aim is applied before the next snapshot arrives', () async {
      final host = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(host.close);
      final client = MatchSession(
        config: configFor(GameMode.story2, 1),
        isHost: false,
        host: '127.0.0.1',
        udpPort: host.port,
        localId: 1,
        peerToken: 'token',
      );
      await client.start();
      addTearDown(() async {
        await client.stop();
        client.dispose();
      });
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final before = client.state.players[1]!.aim;
      client.setAim(const Offset(0, -1));
      // One input frame (33 ms) is well below the 66 ms snapshot cadence.
      await Future<void>.delayed(const Duration(milliseconds: 45));

      final after = client.state.players[1]!.aim;
      expect(
        after.dy,
        lessThan(-0.99),
        reason: 'guest aim stayed at $after (was $before) for 45 ms; rotation only changes at the 15 Hz snapshot, so guests feel a laggy stick',
      );
    });
  });

  group('F4/F5 trigger and reload', () {
    test('empty semi-auto magazine auto-reloads while the trigger is held', () {
      final sim = simulation();
      final player = sim.state.players[1]!;
      player.gunId = 'pistol';
      player.ammo = 1;
      player.spare = 2;
      player.reloadT = 0;
      player.fireCd = 0;

      // A real session consumes shootPressed after the first host tick, while
      // shoot (held) stays true.
      sim.setInput(1, const InputState(shoot: true, shootPressed: true));
      sim.update(1 / 60);
      expect(player.ammo, 0, reason: 'the last round did not fire');

      sim.setInput(1, const InputState(shoot: true));
      for (var i = 0; i < 180; i++) {
        sim.update(1 / 60);
      }

      expect(
        player.reloadT > 0 || player.ammo > 0,
        isTrue,
        reason: 'pistol is empty (0/${player.spare} spare) after 3 s of held fire with no auto-reload; '
            'the trigger must reload and resume without a new press',
      );
    });

    test('automatic weapons already auto-reload and resume on held fire', () {
      final sim = simulation();
      final player = sim.state.players[1]!;
      player.gunId = 'ak47';
      player.ammo = 1;
      player.spare = 2;
      player.reloadT = 0;
      player.fireCd = 0;

      sim.setInput(1, const InputState(shoot: true, shootPressed: true));
      sim.update(1 / 60);
      expect(player.ammo, 0);

      sim.setInput(1, const InputState(shoot: true));
      for (var i = 0; i < 180; i++) {
        sim.update(1 / 60);
      }
      expect(player.ammo, greaterThan(0), reason: 'automatic weapon did not reload/resume while the trigger was held');
    });

    test('a shot hits a zombie already touching the player', () {
      final sim = simulation();
      final player = sim.state.players[1]!;
      final zombie = sim.spawnZombie(
        'normal',
        player.pos + const Offset(20, 0),
        1,
        1,
      )!;
      player.gunId = 'pistol';
      player.ammo = 12;
      player.spare = 5;
      player.reloadT = 0;
      player.fireCd = 0;
      final before = zombie.hp;

      sim.setInput(
        1,
        const InputState(aim: Offset(1, 0), shoot: true, shootPressed: true),
      );
      sim.update(1 / 60);

      expect(
        zombie.hp,
        lessThan(before),
        reason: 'the shot ray started 30 px ahead, inside a zombie that is '
            'already biting you, so melee-range shots missed',
      );
    });

    test('semi-auto fires once per fresh press, not once per frame while held', () {
      for (final gun in ['pistol', 'shotgun', 'awm']) {
        final sim = simulation();
        final player = sim.state.players[1]!;
        final weapon = GameData.instance.weapons[gun]!;
        player.gunId = gun;
        player.ammo = weapon.magSize;
        player.spare = 3;
        player.reloadT = 0;
        player.fireCd = 0;

        sim.setInput(1, const InputState(shoot: true, shootPressed: true));
        sim.update(1 / 60);
        final afterFirst = player.ammo;

        // Trigger stays held, but no new press arrives.
        sim.setInput(1, const InputState(shoot: true));
        for (var i = 0; i < 90; i++) {
          sim.update(1 / 60);
        }

        expect(
          player.ammo,
          afterFirst,
          reason: '$gun fired ${afterFirst - player.ammo} rounds from one held press; a semi-auto needs a fresh press per shot',
        );
      }
    });

    test('reload starts from the input and completes after reloadTime', () {
      final sim = simulation();
      final player = sim.state.players[1]!;
      final pistol = GameData.instance.weapons['pistol']!;
      player.gunId = 'pistol';
      player.ammo = 2;
      player.spare = 2;

      sim.setInput(1, const InputState(reload: true));
      sim.update(1 / 60);
      expect(player.reloadT, greaterThan(0), reason: 'reload input did not start a reload');

      for (var i = 0; i < (pistol.reloadTime * 60).ceil() + 2; i++) {
        sim.update(1 / 60);
      }
      expect(player.ammo, pistol.magSize, reason: 'magazine was not refilled at the end of the reload');
      expect(player.spare, 1);
    });
  });

  group('F7/F8 dropped and map weapons', () {
    // A player drop happens when you swap to a ground weapon: the old gun
    // falls where you stood. The bare hand no longer drops, because that read
    // as the gun vanishing by itself.
    PickupState placeGroundWeapon(GameSimulation sim, String id, Offset at) {
      final pickup = PickupState(
        id: 9000,
        kind: 'gun',
        weaponId: id,
        pos: at,
        ammo: -1,
        spare: -1,
      );
      sim.state.pickups[pickup.id] = pickup;
      return pickup;
    }

    test('a dropped weapon keeps its loaded rounds and five spare magazines', () {
      final sim = simulation();
      final player = sim.state.players[1]!;
      sim.state.pickups.clear();
      player.pos = const Offset(960, 576);
      player.aim = const Offset(1, 0);
      player.gunId = 'awm';
      player.ammo = 3;
      player.spare = 1;
      placeGroundWeapon(sim, 'ak47', player.pos);

      sim.setInput(1, const InputState(interactPressed: true));
      sim.update(1 / 60);

      expect(player.gunId, 'ak47', reason: 'the ground AK was not picked up');
      final drop = sim.state.pickups.values.firstWhere(
        (p) => p.weaponId == 'awm',
        orElse: () => fail('the dropped AWM was never created'),
      );
      expect(drop.ammo, 3, reason: 'dropped loaded rounds were not kept');
      expect(drop.spare, 5, reason: 'a dropped weapon must carry five spare magazines');
      expect(drop.visible, isTrue);
    });

    test('a dropped weapon on the floor survives ten minutes untouched', () {
      final sim = simulation();
      final player = sim.state.players[1]!;
      sim.state.pickups.clear();
      player.pos = const Offset(960, 576);
      player.aim = const Offset(1, 0);
      player.gunId = 'mp40';
      player.ammo = 20;
      player.spare = 2;
      placeGroundWeapon(sim, 'ak47', player.pos);

      sim.setInput(1, const InputState(interactPressed: true));
      sim.update(1 / 60);
      final drop = sim.state.pickups.values.firstWhere((p) => p.weaponId == 'mp40');

      player.pos = const Offset(120, 120);
      sim.setInput(1, const InputState());
      for (var i = 0; i < 600 * 10; i++) {
        sim.update(0.1);
        if (sim.state.ended) break;
      }
      expect(sim.state.pickups.containsKey(drop.id), isTrue, reason: 'the dropped MP40 was removed from the map');
      expect(drop.visible, isTrue, reason: 'the dropped MP40 vanished from the floor without being picked up');
    });

    test('a picked-up dropped weapon does not respawn and duplicate its ammo', () {
      final sim = simulation();
      final player = sim.state.players[1]!;
      sim.state.pickups.clear();
      player.pos = const Offset(960, 576);
      player.aim = const Offset(1, 0);
      player.gunId = 'awm';
      player.ammo = 3;
      player.spare = 1;
      placeGroundWeapon(sim, 'ak47', player.pos);

      sim.setInput(1, const InputState(interactPressed: true));
      sim.update(1 / 60);
      final drop = sim.state.pickups.values.firstWhere((p) => p.weaponId == 'awm');

      // Pick the same drop back up.
      player.pos = drop.pos;
      sim.setInput(1, const InputState());
      sim.update(1 / 60);
      sim.setInput(1, const InputState(interactPressed: true));
      sim.update(1 / 60);
      expect(player.gunId, 'awm');
      expect(sim.state.pickups.containsKey(drop.id), isFalse,
          reason: 'a player drop must be gone once picked up, not hidden for respawn');

      // Walk away and wait past the map-pickup respawn window.
      player.pos = drop.pos + const Offset(400, 0);
      sim.setInput(1, const InputState());
      for (var i = 0; i < 16 * 20; i++) {
        sim.update(1 / 20);
      }

      expect(
        sim.state.pickups.values.any((p) => p.weaponId == 'awm' && p.visible),
        isFalse,
        reason: 'the AWM respawned after pickup while the player still carries it; '
            'the same 3 rounds and 5 spare magazines now exist twice',
      );
    });

    test('map weapon pickups state a lifetime: hidden, then back after 15 s, never deleted', () {
      final sim = simulation();
      final player = sim.state.players[1]!;
      final ak = sim.state.pickups.values.firstWhere((p) => p.weaponId == 'ak47', orElse: () => fail('no AK on the map'));
      player.pos = ak.pos;
      player.aim = const Offset(1, 0);
      player.gunId = '';
      player.ammo = 0;

      sim.setInput(1, const InputState(interactPressed: true));
      sim.update(1 / 60);
      expect(player.gunId, 'ak47');
      expect(ak.visible, isFalse);
      sim.setInput(1, const InputState());

      for (var i = 0; i < 5 * 20; i++) {
        sim.update(1 / 20);
      }
      expect(ak.visible, isFalse, reason: 'map pickup came back before its 15 s respawn window');

      for (var i = 0; i < 11 * 20; i++) {
        sim.update(1 / 20);
      }
      expect(ak.visible, isTrue, reason: 'map pickup did not respawn after 15 s');
      expect(sim.state.pickups.containsKey(ak.id), isTrue, reason: 'map pickup was deleted instead of respawning');
    });
  });

  group('F10 snapshot ordering', () {
    test('an older or replayed snapshot never rewinds aim, ammo or position', () async {
      final port = await freeUdpPort();
      final fakeHost = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, port);
      addTearDown(fakeHost.close);

      final client = MatchSession(
        config: configFor(GameMode.story2, 1),
        isHost: false,
        host: '127.0.0.1',
        udpPort: port,
        localId: 1,
        peerToken: 'token',
      );
      await client.start();
      addTearDown(() async {
        await client.stop();
        client.dispose();
      });

      // Learn the client's ephemeral port from its input stream.
      InternetAddress? address;
      int? clientPort;
      final deadline = DateTime.now().add(const Duration(seconds: 3));
      while (DateTime.now().isBefore(deadline) && clientPort == null) {
        final datagram = fakeHost.receive();
        if (datagram == null) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          continue;
        }
        address = datagram.address;
        clientPort = datagram.port;
      }
      expect(clientPort, isNotNull, reason: 'client never sent an input packet');

      void send(int group, int tick, double x, double y, double ax, double ay, int ammo) {
        final snapshot = {
          'tick': tick,
          'pz': 0,
          'players': [
            {'id': 1, 'x': x, 'y': y, 'hp': 100, 'ax': ax, 'ay': ay, 'am': ammo, 'sp': 2},
          ],
          'zombies': <Object>[],
          'pickups': <Object>[],
          'hazards': <Object>[],
          'effects': <Object>[],
        };
        fakeHost.send(
          utf8.encode(jsonEncode({'t': 's', 'g': group, 'i': 0, 'n': 1, 'd': jsonEncode(snapshot)})),
          address!,
          clientPort!,
        );
      }

      send(10, 200, 500, 500, 0, -1, 7);
      await Future<void>.delayed(const Duration(milliseconds: 150));
      final player = client.state.players[1]!;
      expect(player.pos.dx, closeTo(500, 1));
      expect(player.aim.dy, lessThan(-0.99));
      expect(player.ammo, 7);

      // Delayed older group, then a replay of the group already applied.
      send(9, 199, 100, 100, 1, 0, 30);
      send(10, 150, 900, 900, 1, 0, 30);
      await Future<void>.delayed(const Duration(milliseconds: 200));

      expect(player.pos.dx, closeTo(500, 1), reason: 'stale snapshot rewound position to ${player.pos}');
      expect(player.aim.dy, lessThan(-0.99), reason: 'stale snapshot rewound aim to ${player.aim}');
      expect(player.ammo, 7, reason: 'stale snapshot rewound ammo to ${player.ammo}');
    });
  });

  group('swarm damage mercy window', () {
    test('a ring of bites on one tick lands once', () {
      GameSimulation.debugInvincible = false;
      final sim = simulation();
      sim.state.spawnT = 999;
      final player = sim.state.players[1]!;
      player.maxHp = 100;
      player.hp = 100;

      for (var i = 0; i < 5; i++) {
        sim.debugDamagePlayer(1, 8);
      }

      expect(player.hp, 92, reason: 'five simultaneous bites dealt ${100 - player.hp} damage');
    });

    test('the next bite after the window lands', () {
      GameSimulation.debugInvincible = false;
      final sim = simulation();
      sim.state.spawnT = 999;
      final player = sim.state.players[1]!;
      player.maxHp = 100;
      player.hp = 100;

      sim.debugDamagePlayer(1, 8);
      sim.update(.6);
      sim.debugDamagePlayer(1, 8);

      expect(player.hp, 84, reason: 'bite after the mercy window was ignored');
    });
  });
}

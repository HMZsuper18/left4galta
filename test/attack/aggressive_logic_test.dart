// Aggressive logic audit for Left 4 Galta (2026-12-08).
//
// Every test asserts the behaviour the game must have. On the current tree
// (v0.2.0 / main) these tests FAIL where the defect exists; each failure is
// intentionally a real bug, not a weakened assertion. Defect ids match
// qa/aggressive-2026-12-08.md.
//
// Hermeticity: UDP ports are allocated by the OS on loopback, lobby ports come
// from the server the controller actually opened. No fixed 4243, no LAN.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:left4galta/game/arena.dart';
import 'package:left4galta/game/match_session.dart';
import 'package:left4galta/game/match_state.dart';
import 'package:left4galta/game/simulation.dart';
import 'package:left4galta/models/game_mode.dart';
import 'package:left4galta/models/match_config.dart';
import 'package:left4galta/models/room.dart';
import 'package:left4galta/models/weapon_data.dart';
import 'package:left4galta/models/zombie_data.dart';
import 'package:left4galta/services/game_data.dart';
import 'package:left4galta/services/lan_service.dart';
import 'package:left4galta/services/progress_store.dart';
import 'package:left4galta/services/room_controller.dart';
import 'package:left4galta/services/story_levels.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LocalLan extends LanService {
  @override
  Future<String?> localIp() async => '127.0.0.1';
  @override
  Future<bool> bindWifi() async => true;
  @override
  Future<void> unbindWifi() async {}
  @override
  Future<bool> ensureLocalNetworkPermission() async => true;
  @override
  Future<bool> startAdvertising({required String code, required int port, required String name}) async => true;
  @override
  Future<void> stopAdvertising() async {}
  @override
  Future<void> startDiscovery() async {}
  @override
  Future<void> stopDiscovery() async {}
}

void loadData() {
  final weapons = jsonDecode(File('assets/data/weapons.json').readAsStringSync()) as List;
  for (final item in weapons) {
    final w = WeaponData.fromJson((item as Map).cast<String, dynamic>());
    GameData.instance.weapons[w.id] = w;
  }
  final zombies = jsonDecode(File('assets/data/zombies.json').readAsStringSync()) as List;
  for (final item in zombies) {
    final z = ZombieData.fromJson((item as Map).cast<String, dynamic>());
    GameData.instance.zombies[z.id] = z;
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

GameSimulation simulation(GameMode mode, int level, {int players = 1}) {
  final config = configFor(mode, level, players: players);
  return GameSimulation(
    config: config,
    arena: ArenaGenerator.generate(
      seed: config.seed,
      mode: config.mode.wire,
      pawnCount: config.assignments.length,
      pvp: false,
    ),
    localId: 1,
  );
}

Future<int> freeUdpPort() async {
  final socket = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = socket.port;
  socket.close();
  return port;
}

void main() {
  setUpAll(loadData);
  TestWidgetsFlutterBinding.ensureInitialized();

  test('G1 interacting with a ground weapon equips it (swap is one action)', () {
    // Reproducer: stand on the AK-47 pickup while holding the pistol and press
    // interact once. The pawn drops the pistol and stays empty-handed; the
    // pickup is untouched. A second press often re-picks the dropped pistol.
    final sim = simulation(GameMode.story2, 1);
    final player = sim.state.players[1]!;
    final ak = sim.state.pickups.values.firstWhere((p) => p.weaponId == 'ak47');
    player.pos = ak.pos;
    player.aim = const Offset(1, 0);
    player.gunId = 'pistol';
    player.ammo = 12;
    player.spare = 4;

    sim.setInput(1, const InputState(interactPressed: true));
    sim.update(1 / 60);

    expect(
      player.gunId,
      'ak47',
      reason: 'one interact on a visible AK-47 left the pawn holding "${player.gunId}"',
    );
    expect(ak.visible, isFalse, reason: 'the picked-up weapon is still visible on the floor');
  });

  test('G2 a zombie behind an interior wall paths around it and reaches the player', () {
    // Reproducer: survive level 1, kill all zombies, let one spawn at the north
    // edge (960,96). The north interior wall spans x 760..1160 at y 180..276;
    // the zombie walks to y~157 and stays there forever, 418 px away.
    final sim = simulation(GameMode.story2, 1);
    final player = sim.state.players[1]!;
    player.pos = const Offset(960, 576);
    sim.state.zombies.clear();
    final zombie = sim.spawnZombie('normal', const Offset(960, 96), 1, 1)!;

    for (var i = 0; i < 60 * 30; i++) {
      sim.update(1 / 60);
    }

    final distance = (zombie.pos - player.pos).distance;
    expect(
      distance,
      lessThan(60),
      reason: 'zombie stuck at ${zombie.pos} ($distance px from the player) after 30 s; '
          'a survive wave cannot end while it stands behind the wall',
    );
  });

  test('G3 a guest that stops sending input does not keep moving forever', () async {
    // Reproducer: authenticated guest sends one "move right" packet, then the
    // phone is locked / drops off Wi-Fi. The host keeps the last InputState and
    // walks the pawn into the horde until it dies.
    final port = await freeUdpPort();
    final host = MatchSession(
      config: configFor(GameMode.story2, 1, players: 2),
      isHost: true,
      host: '',
      udpPort: port,
      localId: 1,
      hostTokens: const {2: 'peer-token'},
    );
    await host.start();
    addTearDown(() async {
      await host.stop();
      host.dispose();
    });
    await Future<void>.delayed(const Duration(milliseconds: 150));
    final pawn = host.state.players[2]!;

    final peer = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(peer.close);
    peer.send(
      utf8.encode(jsonEncode({
        't': 'i',
        'id': 2,
        's': 1,
        'mx': 1,
        'my': 0,
        'ax': 0,
        'ay': 0,
        'b': 0,
        'k': 'peer-token',
      })),
      InternetAddress.loopbackIPv4,
      port,
    );

    await Future<void>.delayed(const Duration(milliseconds: 400));
    final before = pawn.pos.dx;
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    final after = pawn.pos.dx;

    expect(
      (after - before).abs(),
      lessThan(5),
      reason: 'pawn drifted ${(after - before).abs().toStringAsFixed(1)} px after 1.2 s of silence; '
          'the host never expires a dead peer\'s last input',
    );
  });

  test('G4 a non-finite aim packet cannot corrupt the host snapshot stream', () {
    // Reproducer: an authenticated guest sends {"ax":1e999}. jsonDecode yields
    // Infinity; dividing by its own length makes the aim NaN; state.toSnapshot()
    // then throws "Infinity or NaN toInt", so the host emits no more snapshots.
    final wire = jsonDecode(
      '{"t":"i","id":1,"s":1,"mx":0,"my":0,"ax":1e999,"ay":0,"b":0}',
    ) as Map<String, dynamic>;
    final input = InputState.fromJson(wire);
    final sim = simulation(GameMode.story2, 1);
    sim.setInput(1, input);
    sim.update(1 / 60);

    final player = sim.state.players[1]!;
    expect(player.aim.dx.isFinite && player.aim.dy.isFinite, isTrue,
        reason: 'non-finite aim ${player.aim} was applied to the pawn');
    expect(
      () => jsonEncode(sim.state.toSnapshot()),
      returnsNormally,
      reason: 'the host can no longer encode a snapshot after a 1e999 aim packet',
    );
  });

  test('G5 an RPG aimed at a zombie damages that zombie', () {
    // Reproducer: stand at (960,576), aim +x at a zombie 200 px away, fire the
    // RPG. The rocket ignores zombies and detonates at the first wall 896 px
    // away; the target takes no damage.
    final sim = simulation(GameMode.story2, 1);
    sim.state.zombies.clear();
    final player = sim.state.players[1]!;
    player.pos = const Offset(960, 576);
    player.aim = const Offset(1, 0);
    player.gunId = 'rpg7';
    player.ammo = 1;
    player.spare = 5;
    final zombie = sim.spawnZombie('normal', const Offset(1160, 576), 1, 1)!;
    final hpBefore = zombie.hp;

    sim.setInput(1, const InputState(aim: Offset(1, 0), shootPressed: true));
    for (var i = 0; i < 5; i++) {
      sim.update(1 / 60);
    }

    expect(
      zombie.hp,
      lessThan(hpBefore),
      reason: 'RPG at a 200 px target left it at ${zombie.hp}/$hpBefore; '
          'the explosion landed at the wall, not on the zombie',
    );
  });

  test('G6 two phones sharing one pawn still get the full 2-phone zombie budget', () {
    // Reproducer: 2 phones choose "ثنائي" (mover + gunner) on one pawn. The
    // budget is keyed to state.players.length (1 pawn), so it uses the solo
    // 0.6x scale although the code documents 0.6 for a solo *phone* only.
    final story = StoryLevels.byIndex(GameMode.story2, 1)!;
    final config = MatchConfig(
      mode: GameMode.story2,
      solo: false,
      seed: story.seed,
      roomCode: '1234',
      matchType: 'none',
      matchLimit: 0,
      players: const [],
      assignments: const [
        MatchAssignment(
          id: 0,
          team: 0,
          name: 'A + B',
          members: [
            {'peer': 1, 'role': 'mover'},
            {'peer': 2, 'role': 'gunner'},
          ],
        ),
      ],
      hostId: 1,
      level: 1,
    );
    final sim = GameSimulation(
      config: config,
      arena: ArenaGenerator.generate(seed: config.seed, mode: 'story2', pawnCount: 1, pvp: false),
      localId: 1,
    );

    expect(sim.state.players.length, 1);
    expect(
      sim.squadScale,
      1.0,
      reason: '2 phones on one pawn used the solo scale ${sim.squadScale}; the wave has '
          '${sim.state.zombies.length} zombies instead of the authored count',
    );
  });

  test('G7 three phones in a duo story-4 room all own a pawn', () async {
    // Reproducer: story4 room, 3 players, "ثنائي". _autoPair pairs seats 0+1
    // and leaves seat 2 unpaired; _buildAssignments drops unpaired phones, so
    // phone 3 gets no pawn and silently controls pawn 0.
    final host = RoomController(LocalLan());
    addTearDown(host.dispose);
    host.isHost = true;
    host.room = RoomSnapshot(
      code: '1234',
      hostId: 1,
      mode: GameMode.story4,
      solo: false,
      matchType: '',
      matchLimit: 0,
      level: 1,
      players: const [
        RoomPlayer(id: 1, name: 'H', seat: 0, pair: -1, role: 'full', ready: true),
        RoomPlayer(id: 2, name: 'A', seat: 1, pair: -1, role: 'full', ready: true),
        RoomPlayer(id: 3, name: 'B', seat: 2, pair: -1, role: 'full', ready: true),
      ],
    );
    MatchConfig? started;
    host.setMatchStartHandler((config, {required isHost, required host, required udpPort}) {
      started = config;
    });

    expect(host.startError, isEmpty);
    await host.startMatch();
    expect(started, isNotNull);

    final assignedPeers = <int>{
      for (final assignment in started!.assignments)
        for (final member in assignment.members) (member['peer'] as num).toInt(),
    };
    expect(
      assignedPeers,
      {1, 2, 3},
      reason: 'assignments cover peers $assignedPeers; a joined phone has no pawn '
          '(assignments=${started!.assignments.length})',
    );
  });

  test('G8 two next-level taps dispatch one start to guests', () async {
    // Reproducer: double-tap "المرحلة التالية". startLevel has no
    // _startDispatched guard, so the guest starts two sessions; the first is
    // stopped 120 ms later, leaking its timers/socket.
    final host = RoomController(LocalLan());
    final guest = RoomController(LocalLan());
    addTearDown(() async {
      await guest.leave();
      guest.dispose();
      await host.leave();
      host.dispose();
    });
    await host.hostRoom(mode: GameMode.story2, solo: false);
    expect(host.room, isNotNull);
    await guest.joinManual(host: '127.0.0.1', port: host.wsPort, code: host.room!.code);
    expect(guest.room, isNotNull);

    var starts = 0;
    guest.setMatchStartHandler((config, {required isHost, required host, required udpPort}) {
      starts++;
    });
    final level2 = configFor(GameMode.story2, 2);
    host.startLevel(level2);
    host.startLevel(level2);
    await Future<void>.delayed(const Duration(milliseconds: 500));

    expect(starts, 1, reason: 'guest received $starts start dispatches for a double next-level tap');
  });

  test('G9 an older snapshot never rewinds the client', () async {
    // Reproducer: host sends tick 100, then a delayed/replayed tick 50. The
    // client has no tick guard, so the later datagram wins and the world jumps
    // backwards. Same for a replayed old group id.
    final port = await freeUdpPort();
    final fakeHost = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, port);
    final client = MatchSession(
      config: configFor(GameMode.story2, 1),
      isHost: false,
      host: '127.0.0.1',
      udpPort: port,
      localId: 2,
      peerToken: 'peer-token',
    );
    await client.start();
    addTearDown(() async {
      fakeHost.close();
      await client.stop();
      client.dispose();
    });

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

    void snapshot(int group, int tick) {
      fakeHost.send(
        utf8.encode(jsonEncode({
          't': 's',
          'g': group,
          'i': 0,
          'n': 1,
          'd': jsonEncode({'tick': tick}),
        })),
        address!,
        clientPort!,
      );
    }

    snapshot(10, 100);
    await Future<void>.delayed(const Duration(milliseconds: 180));
    expect(client.state.tick, 100);

    snapshot(11, 50);
    await Future<void>.delayed(const Duration(milliseconds: 180));
    expect(
      client.state.tick,
      greaterThanOrEqualTo(100),
      reason: 'older tick 50 overwrote tick 100 (state.tick=${client.state.tick})',
    );

    snapshot(12, 200);
    await Future<void>.delayed(const Duration(milliseconds: 180));
    snapshot(9, 1); // replayed, older chunk group
    await Future<void>.delayed(const Duration(milliseconds: 180));
    expect(
      client.state.tick,
      greaterThanOrEqualTo(200),
      reason: 'replayed group 9 / tick 1 rewound the client to ${client.state.tick}',
    );
  });

  test('G10 a continuous wave never overshoots the 24-zombie cap', () {
    // Reproducer: kill/collect/reach/defend levels check "zombies.length < 24"
    // before spawning a whole wave, so 23 zombies + one 13-26 zombie wave jumps
    // the horde well past the cap the spawner claims to enforce.
    final sim = simulation(GameMode.story4, 47, players: 4);
    sim.state.zombies.clear();
    for (var i = 0; i < 23; i++) {
      sim.spawnZombie('normal', const Offset(400, 400), 6, 47);
    }
    expect(sim.state.zombies.length, 23);
    sim.state.spawnT = 0;

    sim.update(1 / 60);

    expect(
      sim.state.zombies.length,
      lessThanOrEqualTo(24),
      reason: 'one spawn tick took the horde from 23 to ${sim.state.zombies.length}',
    );
  });

  test('G15 a dropped weapon carries five spare magazines', () {
    final sim = simulation(GameMode.story2, 1);
    final player = sim.state.players[1]!;
    sim.state.pickups.clear();
    player.pos = const Offset(960, 600);
    player.gunId = 'pistol';
    player.ammo = 3;
    player.spare = 0;
    // Swapping is the supported drop path; the hand alone no longer drops.
    sim.state.pickups[900] = PickupState(
      id: 900,
      kind: 'gun',
      weaponId: 'ak47',
      pos: player.pos,
    );

    sim.setInput(1, const InputState(interactPressed: true));
    sim.update(1 / 60);

    final dropped = sim.state.pickups.values
        .where((p) =>
            p.kind == 'gun' &&
            p.weaponId == 'pistol' &&
            p.visible &&
            !p.respawns)
        .toList();
    expect(dropped, isNotEmpty, reason: 'the pistol was not dropped');
    expect(
      dropped.last.spare,
      5,
      reason: 'a dropped weapon should arrive with five spare magazines',
    );
    expect(dropped.last.ammo, 3, reason: 'the loaded rounds should be preserved');
  });

  test('G11 a completed level 50 restores the campaign frontier on load', () async {
    // Reproducer: completed 1..50, unlocked lost/rolled back to 1 (partial
    // restore or downgrade). _repair computes next=51 and skips the write, so
    // the campaign stays locked at level 1 forever.
    SharedPreferences.setMockInitialValues({
      'story_unlocked_story2': 1,
      'story_completed_story2': List.generate(50, (i) => i + 1).join(','),
    });
    final progress = await ProgressStore.load();

    expect(
      progress.unlocked(GameMode.story2),
      50,
      reason: 'all 50 levels are completed but only level ${progress.unlocked(GameMode.story2)} is unlocked',
    );
  });
}

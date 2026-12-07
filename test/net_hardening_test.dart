import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:left4galta/game/arena.dart';
import 'package:left4galta/game/match_session.dart';
import 'package:left4galta/game/simulation.dart';
import 'package:left4galta/models/game_mode.dart';
import 'package:left4galta/models/match_config.dart';
import 'package:left4galta/models/weapon_data.dart';
import 'package:left4galta/models/zombie_data.dart';
import 'package:left4galta/net/snapshot_codec.dart';
import 'package:left4galta/services/game_data.dart';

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

MatchConfig configFor({int players = 2, int level = 1}) {
  return MatchConfig(
    mode: GameMode.story2,
    solo: true,
    seed: 4242,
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

void main() {
  setUpAll(loadData);
  TestWidgetsFlutterBinding.ensureInitialized();

  test('C2 input without the peer token is ignored', () async {
    final port = 48200 + Random().nextInt(300);
    final host = MatchSession(
      config: configFor(),
      isHost: true,
      host: '',
      udpPort: port,
      localId: 1,
      hostTokens: const {2: 'secret-token'},
    );
    await host.start();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    final pawn = host.state.players[2]!;
    final startX = pawn.pos.dx;
    final attacker = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);

    // No token: a random LAN device must not move anything.
    attacker.send(
      utf8.encode(jsonEncode({'t': 'i', 'id': 2, 's': 1, 'mx': 1, 'my': 0})),
      InternetAddress.loopbackIPv4,
      port,
    );
    // Unknown peer id, even with a plausible token.
    attacker.send(
      utf8.encode(jsonEncode({'t': 'i', 'id': 9999, 's': 1, 'mx': 1, 'my': 0, 'k': 'secret-token'})),
      InternetAddress.loopbackIPv4,
      port,
    );
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(pawn.pos.dx, startX, reason: 'unauthenticated or unknown peers must be ignored');

    // Correct token moves the pawn.
    attacker.send(
      utf8.encode(jsonEncode({'t': 'i', 'id': 2, 's': 1, 'mx': 1, 'my': 0, 'k': 'secret-token'})),
      InternetAddress.loopbackIPv4,
      port,
    );
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(pawn.pos.dx, greaterThan(startX + 1));

    attacker.close();
    await host.stop();
    host.dispose();
  });

  test('C4 replayed or stale input sequences are dropped', () async {
    final port = 48600 + Random().nextInt(300);
    final host = MatchSession(
      config: configFor(),
      isHost: true,
      host: '',
      udpPort: port,
      localId: 1,
      hostTokens: const {2: 'tok'},
    );
    await host.start();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    final pawn = host.state.players[2]!;
    final attacker = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);

    void move(double mx, int seq) => attacker.send(
          utf8.encode(jsonEncode({'t': 'i', 'id': 2, 's': seq, 'mx': mx, 'my': 0, 'k': 'tok'})),
          InternetAddress.loopbackIPv4,
          port,
        );

    move(1, 999);
    await Future<void>.delayed(const Duration(milliseconds: 250));
    final afterNew = pawn.pos.dx;
    expect(afterNew, greaterThan(pawn.pos.dx - 1000)); // sanity, no assertion on absolute
    move(-1, 1);
    await Future<void>.delayed(const Duration(milliseconds: 250));
    expect(pawn.pos.dx, greaterThanOrEqualTo(afterNew - 1), reason: 'a delayed old packet must not rewind the pawn');

    attacker.close();
    await host.stop();
    host.dispose();
  });

  test('C1 a guest reports a lost host instead of freezing', () async {
    final client = MatchSession(
      config: configFor(players: 1),
      isHost: false,
      host: '127.0.0.1',
      udpPort: 48999, // nobody listening
      localId: 2,
    );
    await client.start();
    await Future<void>.delayed(const Duration(seconds: 5));
    expect(client.error, isNotNull);
    await client.stop();
    client.dispose();
  }, timeout: const Timeout(Duration(seconds: 30)));

  test('C3 snapshots stay under the MTU and reassemble at 25 zombies', () {
    final sim = GameSimulation(
      config: configFor(level: 8),
      arena: ArenaGenerator.generate(seed: 4242, mode: 'story2', pawnCount: 2, pvp: false),
      localId: 1,
    );
    for (final data in GameData.instance.zombies.values.take(25)) {
      sim.spawnZombie(data.id, const Offset(900, 500), data.tier, 1);
    }
    final snapshot = sim.state.toSnapshot();
    expect(sim.state.zombies.length, greaterThanOrEqualTo(20));

    final raw = utf8.encode(jsonEncode(snapshot)).length;
    final frames = SnapshotCodec.encode(snapshot, 7);
    for (final frame in frames) {
      final size = utf8.encode(jsonEncode(frame)).length;
      expect(size, lessThan(1200), reason: 'each datagram must fit a 1472-byte MTU');
    }

    // Reassemble out of order, as UDP may deliver them.
    final assembler = SnapshotAssembler();
    final shuffled = [...frames]..shuffle(Random(3));
    Map<String, dynamic>? rebuilt;
    for (final frame in shuffled) {
      rebuilt = assembler.add(frame) ?? rebuilt;
    }
    expect(rebuilt, isNotNull);
    expect(rebuilt!['zombies'], isA<List>());
    expect((rebuilt['zombies'] as List).length, (snapshot['zombies'] as List).length);
    expect(raw, greaterThan(1200), reason: 'the test snapshot should really be multi-chunk');
    expect(frames.length, greaterThan(1));
  });
}

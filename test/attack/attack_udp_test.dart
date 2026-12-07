// Regression tests for the match wire protocol (UDP). Each test asserts the
// behaviour the app must have. The current fixes make all of them pass; they
// guard against the previous defects: unauthenticated input, stale sequence
// numbers, malformed snapshots, silent host loss and >MTU datagrams.
//
// Hermeticity: every UDP port is allocated by the OS on loopback; no test uses
// the machine's LAN address or a fixed port.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:left4galta/game/match_session.dart';
import 'package:left4galta/game/match_state.dart';
import 'package:left4galta/models/game_mode.dart';
import 'package:left4galta/models/match_config.dart';
import 'package:left4galta/models/weapon_data.dart';
import 'package:left4galta/models/zombie_data.dart';
import 'package:left4galta/net/snapshot_codec.dart';
import 'package:left4galta/services/game_data.dart';
import 'package:left4galta/services/story_levels.dart';

const _token = 'test-peer-token';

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

Future<int> freeUdpPort() async {
  final socket = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = socket.port;
  socket.close();
  return port;
}

/// Starts a host session on an OS-chosen port, retrying if the port was taken
/// between the probe and the bind.
Future<MatchSession> startHost({int level = 1, int players = 2}) async {
  for (var attempt = 0; attempt < 5; attempt++) {
    final port = await freeUdpPort();
    final session = MatchSession(
      config: configFor(GameMode.story2, level, players: players),
      isHost: true,
      host: '',
      udpPort: port,
      localId: 1,
      hostTokens: const {2: _token},
    );
    await session.start();
    if (session.error == null) {
      addTearDown(() async {
        await session.stop();
        session.dispose();
      });
      return session;
    }
    session.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  throw StateError('could not bind a local UDP port for the host session');
}

Map<String, dynamic> inputPacket({required double mx, required int seq, String? token, int id = 2}) => {
      't': 'i',
      'id': id,
      's': seq,
      'mx': mx,
      'my': 0,
      'ax': 0,
      'ay': 0,
      'b': 0,
      'k': token,
    };

void main() {
  setUpAll(loadData);
  TestWidgetsFlutterBinding.ensureInitialized();

  test('C1 input without the peer token cannot move a pawn', () async {
    // Reproducer: any LAN device sent {"t":"i","id":2,...} and drove peer 2.
    final host = await startHost();
    await Future<void>.delayed(const Duration(milliseconds: 120));
    final pawn = host.state.players[2]!;
    final startX = pawn.pos.dx;

    final attacker = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(attacker.close);

    Future<void> send(Map<String, dynamic> packet) async {
      attacker.send(utf8.encode(jsonEncode(packet)), InternetAddress.loopbackIPv4, host.udpPort);
    }

    // No token, then a wrong token.
    send(inputPacket(mx: 1, seq: 1));
    send(inputPacket(mx: 1, seq: 2, token: 'wrong-token'));
    await Future<void>.delayed(const Duration(milliseconds: 500));

    expect(
      (pawn.pos.dx - startX).abs(),
      lessThan(1.0),
      reason: 'unauthenticated input moved pawn 2 by ${pawn.pos.dx - startX} px',
    );

    // The same socket with the right token must still work, proving the pawn
    // was reachable and the rejection was authentication, not a dead host.
    send(inputPacket(mx: 1, seq: 3, token: _token));
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(pawn.pos.dx, greaterThan(startX + 1), reason: 'authenticated input was not applied');
  });

  test('C2 a stale sequence number is ignored', () async {
    // Reproducer: seq 999 then seq 1; the older packet won and the pawn
    // snapped backwards.
    final host = await startHost();
    await Future<void>.delayed(const Duration(milliseconds: 120));
    final pawn = host.state.players[2]!;
    final startX = pawn.pos.dx;

    final peer = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(peer.close);
    Future<void> send(double mx, int seq) async {
      peer.send(
        utf8.encode(jsonEncode(inputPacket(mx: mx, seq: seq, token: _token))),
        InternetAddress.loopbackIPv4,
        host.udpPort,
      );
    }

    send(1, 999);
    await Future<void>.delayed(const Duration(milliseconds: 250));
    final afterNew = pawn.pos.dx;
    expect(afterNew, greaterThan(startX + 1), reason: 'newest input was not applied');

    send(-1, 1); // delayed packet from the past
    await Future<void>.delayed(const Duration(milliseconds: 250));
    final afterOld = pawn.pos.dx;

    expect(
      afterOld,
      greaterThanOrEqualTo(afterNew - 1.0),
      reason: 'stale seq 1 rewound the pawn from $afterNew to $afterOld',
    );
  });

  test('C3 a malformed snapshot is dropped, the client keeps running', () async {
    // Reproducer: a snapshot with players:[42] threw TypeError inside the
    // datagram listener.
    final port = await freeUdpPort();
    final fakeHost = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, port);
    addTearDown(fakeHost.close);

    final client = MatchSession(
      config: configFor(GameMode.story2, 1),
      isHost: false,
      host: '127.0.0.1',
      udpPort: port,
      localId: 2,
      peerToken: _token,
    );
    await client.start();
    addTearDown(() async {
      await client.stop();
      client.dispose();
    });

    // Learn the client's ephemeral port from its input stream.
    InternetAddress? clientAddress;
    int? clientPort;
    final deadline = DateTime.now().add(const Duration(seconds: 3));
    while (DateTime.now().isBefore(deadline) && clientPort == null) {
      final datagram = fakeHost.receive();
      if (datagram == null) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        continue;
      }
      clientAddress = datagram.address;
      clientPort = datagram.port;
    }
    expect(clientPort, isNotNull, reason: 'client never sent an input packet');

    void frame(Map<String, dynamic> snapshot) {
      fakeHost.send(
        utf8.encode(jsonEncode({
          't': 's',
          'g': 1,
          'i': 0,
          'n': 1,
          'd': jsonEncode(snapshot),
        })),
        clientAddress!,
        clientPort!,
      );
    }

    // An uncaught error here fails the test by itself; the fix must drop it.
    frame({
      'tick': 1,
      'players': [42],
    });

    await Future<void>.delayed(const Duration(milliseconds: 250));
    expect(
      client.state.players.containsKey(42),
      isFalse,
      reason: 'malformed snapshot inserted player 42 into the client state',
    );

    // A valid snapshot afterwards must still be applied: the client survived.
    frame({'tick': 7});
    await Future<void>.delayed(const Duration(milliseconds: 250));
    expect(client.state.tick, 7, reason: 'client stopped applying snapshots after a malformed one');
    expect(client.error, isNull);
  });

  test('C4 the client reports a lost host instead of freezing', () async {
    // Reproducer: with the host gone the client stayed error-free and ended
    // false forever; the game screen kept rendering a dead match.
    final client = MatchSession(
      config: configFor(GameMode.story2, 1),
      isHost: false,
      host: '127.0.0.1',
      udpPort: await freeUdpPort(),
      localId: 2,
      peerToken: _token,
    );
    await client.start();
    addTearDown(() async {
      await client.stop();
      client.dispose();
    });
    await Future<void>.delayed(const Duration(seconds: 1));
    expect(client.error, isNull, reason: 'client failed before the host was ever silent');

    final deadline = DateTime.now().add(const Duration(seconds: 6));
    while (DateTime.now().isBefore(deadline) && client.error == null) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }

    expect(
      client.error,
      isNotNull,
      reason: 'no connection-lost state after 6 s without a single snapshot',
    );
  });

  test('C5 every snapshot datagram fits the 1472-byte MTU', () async {
    // Reproducer: a 15-zombie snapshot was ~3.4 KB in one datagram.
    final host = await startHost(level: 8);
    await Future<void>.delayed(const Duration(milliseconds: 120));

    // Put a realistic large state on the wire.
    for (var i = 0; i < 15; i++) {
      host.state.zombies[1000 + i] = ZombieState(
        zid: 1000 + i,
        dataId: GameData.instance.zombies.keys.first,
        pos: Offset(100.0 + i * 10, 200),
        hp: 50,
        maxHp: 50,
        tier: 1,
        wave: 1,
      );
    }

    final observer = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(observer.close);
    observer.send(
      utf8.encode(jsonEncode(inputPacket(mx: 0, seq: 1, token: _token))),
      InternetAddress.loopbackIPv4,
      host.udpPort,
    );

    final groups = <int, Map<int, Map<String, dynamic>>>{};
    final totals = <int, int>{};
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (DateTime.now().isBefore(deadline)) {
      final datagram = observer.receive();
      if (datagram == null) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        continue;
      }
      expect(
        datagram.data.length,
        lessThanOrEqualTo(1472),
        reason: 'snapshot datagram is ${datagram.data.length} bytes, above the LAN MTU',
      );
      final frame = (jsonDecode(utf8.decode(datagram.data)) as Map).cast<String, dynamic>();
      final group = (frame['g'] as num).toInt();
      final index = (frame['i'] as num).toInt();
      totals[group] = (frame['n'] as num).toInt();
      groups.putIfAbsent(group, () => {})[index] = frame;
      if (groups[group]!.length == totals[group]) break;
    }

    expect(groups, isNotEmpty, reason: 'host sent no snapshot to the authenticated observer');
    final completeKey = groups.keys.firstWhere((key) => groups[key]!.length == totals[key]);
    final complete = groups[completeKey]!;
    final assembler = SnapshotAssembler();
    Map<String, dynamic>? snapshot;
    for (final index in complete.keys.toList()..sort()) {
      snapshot = assembler.add(complete[index]!) ?? snapshot;
    }
    expect(snapshot, isNotNull, reason: 'chunked snapshot could not be reassembled');
    expect((snapshot!['zombies'] as List).length, greaterThanOrEqualTo(15));
  });
}

// Regression tests for the lobby protocol. Each test asserts the behaviour
// the app must have; B1/B2/B5 currently fail and must pass once the defects
// are fixed.
//
// Hermeticity: the fake LanService removes Android channels and the machine's
// real Wi-Fi address; clients always dial the port RoomController actually
// reported (never 4243). RoomController.hostRoom still picks its port base
// inside lib/, so tests never assume a particular number.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:left4galta/models/game_mode.dart';
import 'package:left4galta/services/lan_service.dart';
import 'package:left4galta/services/room_controller.dart';

/// LAN stub: loopback IP, permissions and advertising always succeed, no
/// method/event channels and no dependency on the host machine's interfaces.
class TestLan extends LanService {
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

class Peer {
  Peer(this.ws) {
    ws.listen((raw) {
      try {
        inbox.add((jsonDecode(raw as String) as Map).cast<String, dynamic>());
      } catch (_) {}
    }, onDone: () => closed = true, onError: (_) => closed = true);
  }

  final WebSocket ws;
  final List<Map<String, dynamic>> inbox = [];
  bool closed = false;

  void send(Map<String, dynamic> message) => ws.add(jsonEncode(message));

  Future<Map<String, dynamic>> waitFor(
    bool Function(Map<String, dynamic>) test, {
    Duration timeout = const Duration(seconds: 3),
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      for (final message in inbox) {
        if (test(message)) return message;
      }
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    throw StateError('timeout; inbox=$inbox closed=$closed');
  }
}

Future<void> waitUntil(bool Function() test, {Duration timeout = const Duration(seconds: 3)}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    if (test()) return;
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('B1 one socket joining twice never creates a duplicate player', () async {
    // Reproducer: story4 room, one guest sends join twice; the room gains a
    // second entry with the same peer id and the match can start with one
    // phone owning two pawns.
    final host = RoomController(TestLan());
    addTearDown(() async {
      await host.leave();
      host.dispose();
    });
    await host.hostRoom(mode: GameMode.story4, solo: false);
    expect(host.room, isNotNull, reason: 'host could not open a room on the loopback stub');
    final port = host.wsPort;
    final code = host.room!.code;

    final guest = Peer(await WebSocket.connect('ws://127.0.0.1:$port/ws'));
    addTearDown(() => guest.ws.close());
    guest.send({'t': 'join', 'code': code, 'name': 'A'});
    await guest.waitFor((m) => m['t'] == 'welcome');

    guest.send({'t': 'join', 'code': code, 'name': 'A'});
    await Future<void>.delayed(const Duration(milliseconds: 700));

    final ids = host.room!.players.map((player) => player.id).toList();
    expect(
      ids.where((id) => id == 2).length,
      1,
      reason: 'one websocket produced ${ids.where((id) => id == 2).length} players with peer id 2; ids=$ids',
    );
    expect(ids.length, ids.toSet().length, reason: 'duplicate peer ids in the room: $ids');
  });

  test('B2 a malformed join is answered, not thrown', () async {
    // Reproducer: join with a numeric code. The host handler throws TypeError
    // and never replies, so the guest waits out its join timeout.
    final errors = <Object>[];
    late RoomController host;
    late Peer bad;
    late Peer good;
    var answered = false;
    var validWelcome = false;
    Object? bodyError;

    // The host's websocket listeners are registered inside this zone, so an
    // uncaught handler error is captured here instead of failing globally.
    await runZonedGuarded(() async {
      try {
        host = RoomController(TestLan());
        await host.hostRoom(mode: GameMode.story2, solo: false);
        final port = host.wsPort;
        final code = host.room!.code;

        bad = Peer(await WebSocket.connect('ws://127.0.0.1:$port/ws'));
        bad.send({'t': 'join', 'code': 1234, 'name': 'A'});

        final deadline = DateTime.now().add(const Duration(seconds: 2));
        while (DateTime.now().isBefore(deadline)) {
          answered = bad.closed || bad.inbox.any((m) => m['t'] == 'error');
          if (answered) break;
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }

        good = Peer(await WebSocket.connect('ws://127.0.0.1:$port/ws'));
        good.send({'t': 'join', 'code': code, 'name': 'B'});
        final welcome = await good.waitFor((m) => m['t'] == 'welcome', timeout: const Duration(seconds: 2));
        validWelcome = welcome['t'] == 'welcome';
      } catch (error) {
        bodyError = error;
      }
    }, (error, stack) {
      errors.add(error);
    });

    await bad.ws.close();
    await good.ws.close();
    await host.leave();
    host.dispose();

    expect(bodyError, isNull, reason: 'test body failed: $bodyError');
    expect(errors, isEmpty, reason: 'a malformed packet raised in the host: $errors');
    expect(answered, isTrue, reason: 'malformed join got neither an error reply nor a close');
    expect(validWelcome, isTrue, reason: 'a well-formed join after the malformed one did not succeed');
  });

  test('B5 a double start dispatches the match start once', () async {
    // Reproducer: two startMatch() calls (double tap / duplicate event) invoke
    // the guest's match-start handler twice; the second call can build a
    // second MatchSession and leak its timers.
    final host = RoomController(TestLan());
    final guest = RoomController(TestLan());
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

    host.startMatch();
    host.startMatch();
    await waitUntil(() => starts >= 1, timeout: const Duration(seconds: 2));
    await Future<void>.delayed(const Duration(milliseconds: 400));

    expect(starts, 1, reason: 'the guest received $starts start dispatches for one match');
  });
}

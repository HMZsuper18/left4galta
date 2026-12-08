// Game-feel regression suite: the real touch controls, driven headlessly.
//
// These widget tests pump the production GameScreen as a guest, read touch
// packets off a loopback UDP socket and assert what the player should get.
// No product code is changed. Tests marked reproduce a defect on
// 60eb31d; the rest are guard rails that already pass.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:left4galta/game/match_session.dart';
import 'package:left4galta/models/game_mode.dart';
import 'package:left4galta/models/match_config.dart';
import 'package:left4galta/models/room.dart';
import 'package:left4galta/models/weapon_data.dart';
import 'package:left4galta/models/zombie_data.dart';
import 'package:left4galta/services/game_data.dart';
import 'package:left4galta/services/lan_service.dart';
import 'package:left4galta/services/progress_store.dart';
import 'package:left4galta/services/room_controller.dart';
import 'package:left4galta/services/settings_store.dart';
import 'package:left4galta/services/story_levels.dart';
import 'package:left4galta/ui/screens/game_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

MatchConfig configFor(GameMode mode, int level) {
  final story = StoryLevels.byIndex(mode, level)!;
  return MatchConfig(
    mode: mode,
    solo: true,
    seed: story.seed,
    roomCode: '1234',
    matchType: 'none',
    matchLimit: 0,
    players: const [RoomPlayer(id: 1, name: 'P1', seat: 0, pair: 0, role: 'full', ready: true)],
    assignments: [
      MatchAssignment(id: 1, team: 0, name: 'P1', members: [
        {'peer': 1, 'role': 'full'},
      ]),
    ],
    hostId: 1,
    level: level,
  );
}

/// Drives the production GameScreen as a guest and captures the input packets
/// the session sends to the fake host.
class _Harness {
  _Harness(this.tester, this.host, this.session, this.controller);

  final WidgetTester tester;
  final RawDatagramSocket host;
  final MatchSession session;
  final RoomController controller;

  List<Map<String, dynamic>> drain() {
    final packets = <Map<String, dynamic>>[];
    while (true) {
      final datagram = host.receive();
      if (datagram == null) break;
      final decoded = jsonDecode(utf8.decode(datagram.data));
      if (decoded is Map) packets.add(decoded.cast<String, dynamic>());
    }
    return packets;
  }

  /// Advances fake timers and lets the real UDP socket deliver.
  Future<void> settle([int ms = 60]) async {
    await tester.pump(Duration(milliseconds: ms));
    await tester.runAsync(() => Future<void>.delayed(Duration(milliseconds: ms)));
  }

  Future<void> dispose() async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    controller.dispose();
  }
}

Future<_Harness> _pumpGame(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  final settings = await SettingsStore.load();
  final progress = await ProgressStore.load();
  final controller = RoomController(LanService())..isHost = false;
  final host = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(host.close);

  tester.view.physicalSize = const Size(1280, 720);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider<SettingsStore>.value(value: settings),
      ChangeNotifierProvider<ProgressStore>.value(value: progress),
      ChangeNotifierProvider<RoomController>.value(value: controller),
    ],
    child: MaterialApp(
      home: GameScreen(
        config: configFor(GameMode.story2, 1),
        isHost: false,
        host: '127.0.0.1',
        udpPort: host.port,
        localId: 1,
      ),
    ),
  ));
  await tester.pump();
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));

  final controls = tester.widget(find.byWidgetPredicate((w) => w.runtimeType.toString() == '_Controls'));
  final dynamic dynamicControls = controls;
  final session = dynamicControls.session as MatchSession;
  return _Harness(tester, host, session, controller);
}

Rect actionButton(WidgetTester tester, {required bool topRight, required bool bottomRight}) {
  final buttons = find.byWidgetPredicate((w) => w.runtimeType.toString() == '_ActionButton');
  final rects = buttons.evaluate().map((e) => tester.getRect(find.byWidget(e.widget))).toList();
  return rects.firstWhere((r) {
    if (topRight) return r.center.dx > 640 && r.center.dy < 100;
    if (bottomRight) return r.center.dx > 640 && r.center.dy > 400;
    return r.center.dx < 640 && r.center.dy > 400;
  });
}

double magnitude(Map<String, dynamic> p, String x, String y) {
  final dx = (p[x] as num?)?.toDouble() ?? 0;
  final dy = (p[y] as num?)?.toDouble() ?? 0;
  return math.sqrt(dx * dx + dy * dy);
}

void main() {
  setUpAll(loadData);
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMessageHandler(
      'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
      (message) async => const StandardMessageCodec().encodeMessage(<Object?>[null]),
    );
  });

  testWidgets('F1 joystick origin is the pointer-down point', (tester) async {
    final h = await _pumpGame(tester);
    h.drain();

    // The base is drawn bottom-left at ~(90, 624). Touch far away from it and
    // move 1 px: the stick must start at the thumb and stay near zero.
    final gesture = await tester.startGesture(const Offset(100, 300));
    await gesture.moveBy(const Offset(1, 1));
    await h.settle(60);

    final packets = h.drain();
    expect(packets, isNotEmpty, reason: 'no input packet was sent');
    final last = packets.last;
    expect(
      magnitude(last, 'mx', 'my'),
      lessThan(0.1),
      reason: 'a 1 px touch 324 px from the base sent move (${last['mx']}, ${last['my']}); '
          'the stick measured from the fixed corner, not from the finger, so any distant touch is near-full speed',
    );

    await gesture.up();
    await h.dispose();
  });

  testWidgets('F2 move and aim pointers coexist and release independently', (tester) async {
    final h = await _pumpGame(tester);
    h.drain();

    final move = await tester.startGesture(const Offset(120, 300));
    await move.moveBy(const Offset(60, 0));
    final aim = await tester.startGesture(const Offset(1100, 300));
    await aim.moveBy(const Offset(0, -60));
    await h.settle(60);

    final both = h.drain().last;
    expect(magnitude(both, 'mx', 'my'), greaterThan(0.5), reason: 'move was lost while aiming');
    expect(magnitude(both, 'ax', 'ay'), greaterThan(0.5), reason: 'aim was lost while moving');

    await aim.up();
    await h.settle(60);
    final afterAimRelease = h.drain().last;
    expect(magnitude(afterAimRelease, 'mx', 'my'), greaterThan(0.5), reason: 'releasing the aim pointer cleared movement');
    expect(magnitude(afterAimRelease, 'ax', 'ay'), lessThan(0.05), reason: 'released aim pointer stayed active');

    await move.up();
    await h.dispose();
  });

  testWidgets('F5 holding aim does not turn a semi-auto pistol into automatic', (tester) async {
    final h = await _pumpGame(tester);
    h.drain();

    // One physical touch: hold the aim stick past the fire threshold for 0.5 s.
    final aim = await tester.startGesture(const Offset(1100, 300));
    await aim.moveBy(const Offset(0, -80));
    await h.settle(500);

    final packets = h.drain();
    final freshPresses = packets.where((p) => (((p['b'] as num?)?.toInt() ?? 0) & 2) != 0).length;
    expect(
      freshPresses,
      lessThanOrEqualTo(1),
      reason: 'one continuous aim hold produced $freshPresses fresh trigger presses in 500 ms; '
          'the pistol (fire interval 0.5 s) is being re-pressed every 90 ms and fires like an automatic',
    );

    await aim.up();
    await h.dispose();
  });

  testWidgets('F6 reload reacts on pointer down, before the finger lifts', (tester) async {
    final h = await _pumpGame(tester);
    final rect = actionButton(tester, topRight: false, bottomRight: true);
    h.drain();

    final press = await tester.startGesture(rect.center);
    await h.settle(80);

    final packets = h.drain();
    expect(
      packets.any((p) => (((p['b'] as num?)?.toInt() ?? 0) & 4) != 0),
      isTrue,
      reason: 'holding the reload button for 80 ms sent no reload input; it waits for tap-up',
    );

    // A small finger move must not cancel the reload that already started.
    await press.moveBy(const Offset(12, 0));
    await h.settle(40);
    await press.up();
    await h.dispose();
  });

  testWidgets('F9 pause responds on pointer down', (tester) async {
    final h = await _pumpGame(tester);
    final rect = actionButton(tester, topRight: true, bottomRight: false);
    final press = await tester.startGesture(rect.center);
    await h.settle(80);

    expect(h.session.paused, isTrue, reason: 'pause did not react within 80 ms of pointer down');

    await press.up();
    await h.dispose();
  });

  testWidgets('F9 resume responds within 100 ms of pointer down', (tester) async {
    final h = await _pumpGame(tester);
    final pauseRect = actionButton(tester, topRight: true, bottomRight: false);
    final pause = await tester.startGesture(pauseRect.center);
    await h.settle(60);
    await pause.up();
    await h.settle(40);
    expect(h.session.paused, isTrue);

    final resumeText = find.text('استئناف');
    expect(resumeText, findsOneWidget, reason: 'pause overlay has no resume button');
    final resume = await tester.startGesture(tester.getCenter(resumeText));
    await h.settle(90);

    expect(
      h.session.paused,
      isFalse,
      reason: 'holding resume for 90 ms did not resume; the button fires only on tap-up',
    );

    await resume.up();
    await h.dispose();
  });
}

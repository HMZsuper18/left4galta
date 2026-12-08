// Aggressive layout audit: the lobby is the second screen every player sees,
// and it had no small-phone / large-text coverage (only level select did).
//
// G12 asserts no RenderFlex overflow. On the current tree both cases overflow:
//   568x320 @100%: 1 px bottom (seats card), 39 px right and 59 px bottom (sidebar)
//   800x360 @200%: 279 px right (header), 96 px bottom (sidebar)
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:left4galta/models/game_mode.dart';
import 'package:left4galta/models/room.dart';
import 'package:left4galta/services/lan_service.dart';
import 'package:left4galta/services/room_controller.dart';
import 'package:left4galta/ui/screens/lobby_screen.dart';
import 'package:provider/provider.dart';

Widget harness(RoomController controller, double textScale) {
  return ChangeNotifierProvider<RoomController>.value(
    value: controller,
    child: MaterialApp(
      locale: const Locale('ar'),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('ar'), Locale('en')],
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: const LobbyScreen(),
    ),
  );
}

Future<Object?> pumpLobby(
  WidgetTester tester, {
  required Size size,
  required double textScale,
  required GameMode mode,
  required int players,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final controller = RoomController(LanService())..isHost = true;
  controller.room = RoomSnapshot(
    code: '1234',
    hostId: 1,
    mode: mode,
    solo: true,
    matchType: '',
    matchLimit: 0,
    level: 1,
    players: [
      for (var i = 0; i < players; i++)
        RoomPlayer(id: i + 1, name: 'لاعب ${i + 1}', seat: i, pair: -1, role: 'full', ready: true),
    ],
  );
  addTearDown(controller.dispose);

  await tester.pumpWidget(harness(controller, textScale));
  await tester.pumpAndSettle();
  return tester.takeException();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('G12 lobby fits a 480p phone (568x320)', (tester) async {
    final error = await pumpLobby(
      tester,
      size: const Size(568, 320),
      textScale: 1,
      mode: GameMode.story2,
      players: 1,
    );
    expect(error, isNull, reason: 'lobby overflowed at 568x320: $error');
  });

  testWidgets('G12 lobby fits 800x360 at 200% text', (tester) async {
    final error = await pumpLobby(
      tester,
      size: const Size(800, 360),
      textScale: 2,
      mode: GameMode.story4,
      players: 4,
    );
    expect(error, isNull, reason: 'lobby overflowed at 800x360 @200%: $error');
  });
}

// Regression tests for the Arabic level-select layout and corrupt progress.
// D1-D3 currently fail and must pass once the defects are fixed; D4 is the
// baseline size that already fits.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:left4galta/models/game_mode.dart';
import 'package:left4galta/services/lan_service.dart';
import 'package:left4galta/services/progress_store.dart';
import 'package:left4galta/services/room_controller.dart';
import 'package:left4galta/ui/screens/level_select_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget harness(ProgressStore progress, RoomController controller, {double textScale = 1}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: progress),
      ChangeNotifierProvider.value(value: controller),
    ],
    child: MaterialApp(
      locale: const Locale('ar'),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('ar'), Locale('en')],
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: const LevelSelectScreen(mode: GameMode.story2),
    ),
  );
}

Future<Object?> pumpLevelSelect(
  WidgetTester tester, {
  required Size size,
  double textScale = 1,
  Map<String, Object> prefs = const {},
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final progress = await ProgressStore.load();
  final controller = RoomController(LanService());
  addTearDown(controller.dispose);
  await tester.pumpWidget(harness(progress, controller, textScale: textScale));
  await tester.pumpAndSettle();
  return tester.takeException();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('D1 corrupt progress is recovered without breaking level select', (tester) async {
    // Reproducer: story_completed_story2 stored as an int; the screen threw
    // TypeError and stayed broken until app data was cleared.
    final error = await pumpLevelSelect(
      tester,
      size: const Size(1280, 800),
      prefs: {'story_completed_story2': 5},
    );

    expect(error, isNull, reason: 'corrupt progress surfaced as $error');
    expect(find.text('قصة تعاونية'), findsOneWidget);
  });

  testWidgets('D2 level select fits at 200% text scale', (tester) async {
    // Reproducer: RenderFlex overflowed by 706 px at 800x360 @200%.
    final error = await pumpLevelSelect(tester, size: const Size(800, 360), textScale: 2);
    expect(error, isNull, reason: 'layout overflow at 200% text scale: $error');
  });

  testWidgets('D3 level select fits a 480p phone (568x320)', (tester) async {
    // Reproducer: RenderFlex overflowed by 309 px at 568x320 @100%.
    final error = await pumpLevelSelect(tester, size: const Size(568, 320));
    expect(error, isNull, reason: 'layout overflow on a 480p phone: $error');
  });

  testWidgets('D4 level select fits 800x360 at 100% (already correct)', (tester) async {
    final error = await pumpLevelSelect(tester, size: const Size(800, 360));
    expect(error, isNull);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:left4galta/models/game_mode.dart';
import 'package:left4galta/services/lan_service.dart';
import 'package:left4galta/services/progress_store.dart';
import 'package:left4galta/services/room_controller.dart';
import 'package:left4galta/ui/screens/level_select_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('level select renders 50 levels and story intro', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final progress = await ProgressStore.load();
    final controller = RoomController(LanService());
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: progress),
          ChangeNotifierProvider.value(value: controller),
        ],
        child: const MaterialApp(home: LevelSelectScreen(mode: GameMode.story2)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('قصة تعاونية'), findsOneWidget);
    expect(find.text('الموسم الأول • 50 مرحلة'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(find.byIcon(Icons.lock_rounded), findsWidgets);

    await tester.tap(find.text('القصة'));
    await tester.pumpAndSettle();
    expect(find.text('الموسم الأول'), findsOneWidget);
    expect(find.textContaining('بوستر امبوستر'), findsOneWidget);
    await tester.tap(find.text('يلا نبدأ'));
    await tester.pumpAndSettle();
    expect(find.text('الموسم الأول'), findsNothing);
  });

  testWidgets('completing a level unlocks the next', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final progress = await ProgressStore.load();
    final controller = RoomController(LanService());
    await progress.complete(GameMode.story2, 1);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: progress),
          ChangeNotifierProvider.value(value: controller),
        ],
        child: const MaterialApp(home: LevelSelectScreen(mode: GameMode.story2)),
      ),
    );
    await tester.pumpAndSettle();

    expect(progress.unlocked(GameMode.story2), 2);
    expect(progress.isCompleted(GameMode.story2, 1), isTrue);
    expect(find.textContaining('1 / 50'), findsOneWidget);
  });


  testWidgets('level select fits a phone landscape', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(800, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final progress = await ProgressStore.load();
    final controller = RoomController(LanService());
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: progress),
          ChangeNotifierProvider.value(value: controller),
        ],
        child: const MaterialApp(home: LevelSelectScreen(mode: GameMode.story2)),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('القصة'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('الموسم الأول'), findsOneWidget);
  });
}

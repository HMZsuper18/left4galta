import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'services/app_lifecycle.dart';
import 'services/lan_service.dart';
import 'services/room_controller.dart';
import 'services/settings_store.dart';
import 'services/progress_store.dart';
import 'theme/app_theme.dart';
import 'dev_launch.dart';
import 'ui/screens/home_screen.dart';
import 'ui/screens/level_select_screen.dart';
import 'models/game_mode.dart';

class Left4GaltaApp extends StatefulWidget {
  const Left4GaltaApp({
    super.key,
    required this.settings,
    required this.lan,
    required this.progress,
    this.devLaunch,
  });

  final SettingsStore settings;
  final LanService lan;
  final ProgressStore progress;
  final DevLaunch? devLaunch;

  @override
  State<Left4GaltaApp> createState() => _Left4GaltaAppState();
}

class _Left4GaltaAppState extends State<Left4GaltaApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _immersive();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    AppLifecycle.update(state);
    if (state == AppLifecycleState.resumed) _immersive();
  }

  void _immersive() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarIconBrightness: Brightness.light,
    ));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: widget.settings),
        ChangeNotifierProvider.value(value: widget.progress),
        Provider.value(value: widget.lan),
        ChangeNotifierProvider(create: (_) => RoomController(widget.lan)),
      ],
      child: MaterialApp(
        title: 'ليفت فور جلطة',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.dark,
        darkTheme: AppTheme.dark,
        themeMode: ThemeMode.dark,
        locale: const Locale('ar'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ar'), Locale('en')],
        home: widget.devLaunch == null
            ? const HomeScreen()
            : widget.devLaunch!.levelSelect != null
                ? LevelSelectScreen(mode: GameMode.fromWire(widget.devLaunch!.levelSelect!))
                : DevLaunchGate(config: widget.devLaunch!),
      ),
    );
  }
}

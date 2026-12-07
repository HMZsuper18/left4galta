import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'dev_launch.dart';
import 'services/game_data.dart';
import 'game/simulation.dart';
import 'services/audio_service.dart';
import 'services/lan_service.dart';
import 'services/progress_store.dart';
import 'services/settings_store.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  await GameData.instance.load();
  final settings = await SettingsStore.load();
  await AudioService.instance.init(
    FlameAudioBackend(),
    muted: settings.muted,
    master: settings.masterVolume,
    sfx: settings.sfxVolume,
  );
  final progress = await ProgressStore.load();
  final lan = LanService();
  final dev = DevLaunch.parse(args);
  DevRuntime.escapeChoice = dev.escapeChoice;
  DevRuntime.autoRetry = dev.autoRetry;
  DevRuntime.autoWin = dev.autoWin;
  DevRuntime.autoNext = dev.autoNext;
  DevRuntime.invincible = dev.invincible;
  GameSimulation.debugInvincible = dev.invincible;
  runApp(Left4GaltaApp(
    settings: settings,
    lan: lan,
    progress: progress,
    devLaunch: dev.active || dev.levelSelect != null ? dev : null,
  ));
  WidgetsBinding.instance.addPostFrameCallback((_) {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  });
}

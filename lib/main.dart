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
  // Opt-in frame probe (`flutter build apk --dart-define=PERF_PROBE=true`).
  // Screen recording drops unchanged frames on this tablet, so it cannot
  // measure FPS; Flutter's own frame timings can.
  if (const bool.fromEnvironment('PERF_PROBE')) {
    final samples = <int>[];
    final build = <int>[];
    final raster = <int>[];
    WidgetsBinding.instance.addTimingsCallback((timings) {
      for (final t in timings) {
        samples.add(t.totalSpan.inMicroseconds);
        build.add(t.buildDuration.inMicroseconds);
        raster.add(t.rasterDuration.inMicroseconds);
      }
      if (samples.length >= 60) {
        double meanOf(List<int> v) =>
            v.reduce((a, b) => a + b) / v.length / 1000;
        final mean = meanOf(samples);
        samples.sort();
        final p95 = samples[(samples.length * .95).floor()] / 1000;
        debugPrint(
          'FPSPROBE n=${samples.length} '
          'mean=${mean.toStringAsFixed(1)}ms '
          'build=${meanOf(build).toStringAsFixed(1)}ms '
          'raster=${meanOf(raster).toStringAsFixed(1)}ms '
          'p95=${p95.toStringAsFixed(1)}ms '
          'fps=${(1000 / mean).toStringAsFixed(1)}',
        );
        samples.clear();
        build.clear();
        raster.clear();
      }
    });
  }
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
  // Perf builds can survive a long window without the level ending early
  // (`--dart-define=PERF_GOD=true`). Never on in a normal build.
  GameSimulation.debugInvincible = dev.invincible ||
      const bool.fromEnvironment('PERF_GOD');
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

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// True only when the app is really in the background. `inactive` (a
/// notification shade, a transient focus loss) is deliberately ignored so a
/// multiplayer host cannot freeze guests by pulling the shade down.
class AppLifecycle {
  static final ValueNotifier<bool> inBackground = ValueNotifier<bool>(false);

  static void update(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        inBackground.value = true;
        break;
      case AppLifecycleState.resumed:
        inBackground.value = false;
        break;
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }
}

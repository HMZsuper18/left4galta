import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'audio_service.dart';

class SettingsStore extends ChangeNotifier {
  SettingsStore._(
    this._prefs, {
    required this.masterVolume,
    required this.sfxVolume,
    required this.muted,
    required this.aimSensitivity,
    required this.joystickScale,
    required this.joystickOpacity,
    required this.autoFire,
  });

  final SharedPreferences _prefs;
  double masterVolume;
  double sfxVolume;
  bool muted;
  double aimSensitivity;
  double joystickScale;
  double joystickOpacity;
  bool autoFire;

  static Future<SettingsStore> load() async {
    final prefs = await SharedPreferences.getInstance();
    return SettingsStore._(
      prefs,
      masterVolume: prefs.getDouble('master') ?? .8,
      sfxVolume: prefs.getDouble('sfx') ?? .8,
      muted: prefs.getBool('muted') ?? false,
      aimSensitivity: prefs.getDouble('aim') ?? 1,
      joystickScale: prefs.getDouble('joy_size') ?? 1,
      joystickOpacity: prefs.getDouble('joy_alpha') ?? .72,
      autoFire: prefs.getBool('auto_fire') ?? true,
    );
  }

  Future<void> update({
    double? master,
    double? sfx,
    bool? muted,
    double? aim,
    double? joystickScale,
    double? joystickOpacity,
    bool? autoFire,
  }) async {
    masterVolume = master ?? masterVolume;
    sfxVolume = sfx ?? sfxVolume;
    this.muted = muted ?? this.muted;
    aimSensitivity = aim ?? aimSensitivity;
    this.joystickScale = joystickScale ?? this.joystickScale;
    this.joystickOpacity = joystickOpacity ?? this.joystickOpacity;
    this.autoFire = autoFire ?? this.autoFire;
    await _prefs.setDouble('master', masterVolume);
    await _prefs.setDouble('sfx', sfxVolume);
    await _prefs.setBool('muted', this.muted);
    AudioService.instance.configure(master: masterVolume, sfx: sfxVolume, muted: this.muted);
    await _prefs.setDouble('aim', aimSensitivity);
    await _prefs.setDouble('joy_size', this.joystickScale);
    await _prefs.setDouble('joy_alpha', this.joystickOpacity);
    await _prefs.setBool('auto_fire', this.autoFire);
    notifyListeners();
  }

  Future<void> reset() async {
    masterVolume = .8;
    sfxVolume = .8;
    muted = false;
    aimSensitivity = 1;
    joystickScale = 1;
    joystickOpacity = .72;
    autoFire = true;
    await _prefs.setDouble('master', masterVolume);
    await _prefs.setDouble('sfx', sfxVolume);
    await _prefs.setBool('muted', muted);
    AudioService.instance.configure(master: masterVolume, sfx: sfxVolume, muted: muted);
    await _prefs.setDouble('aim', aimSensitivity);
    await _prefs.setDouble('joy_size', joystickScale);
    await _prefs.setDouble('joy_alpha', joystickOpacity);
    await _prefs.setBool('auto_fire', autoFire);
    notifyListeners();
  }
}

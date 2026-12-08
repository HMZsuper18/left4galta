import 'dart:convert';
import 'package:flutter/services.dart';
import '../models/weapon_data.dart';
import '../models/zombie_data.dart';

class GameData {
  GameData._();

  static final GameData instance = GameData._();
  final Map<String, WeaponData> weapons = {};
  final Map<String, ZombieData> zombies = {};
  final Map<String, Rect> weaponFrames = {};
  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    final weaponsJson = jsonDecode(await rootBundle.loadString('assets/data/weapons.json')) as List;
    final zombiesJson = jsonDecode(await rootBundle.loadString('assets/data/zombies.json')) as List;
    final framesJson = jsonDecode(await rootBundle.loadString('assets/data/weapon_frames.json')) as Map;
    for (final item in weaponsJson) {
      final weapon = WeaponData.fromJson((item as Map).cast<String, dynamic>());
      weapons[weapon.id] = weapon;
    }
    for (final item in zombiesJson) {
      final zombie = ZombieData.fromJson((item as Map).cast<String, dynamic>());
      zombies[zombie.id] = zombie;
    }
    for (final entry in framesJson.entries) {
      final v = (entry.value as List).cast<num>();
      weaponFrames[entry.key as String] = Rect.fromLTWH(
        v[0].toDouble(),
        v[1].toDouble(),
        v[2].toDouble(),
        v[3].toDouble(),
      );
    }
    _loaded = true;
  }

  WeaponData weapon(String id) => weapons[id] ?? weapons['pistol']!;
  ZombieData zombie(String id) => zombies[id] ?? zombies['normal']!;
}

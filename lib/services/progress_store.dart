import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/game_mode.dart';
import 'story_levels.dart';

class ProgressStore extends ChangeNotifier {
  ProgressStore._(this._prefs);

  final SharedPreferences _prefs;

  static const _unlockedPrefix = 'story_unlocked_';
  static const _completedPrefix = 'story_completed_';

  static String _unlockedKey(GameMode mode) => '$_unlockedPrefix${mode.wire}';
  static String _completedKey(GameMode mode) => '$_completedPrefix${mode.wire}';

  static Future<ProgressStore> load() async {
    final store = ProgressStore._(await SharedPreferences.getInstance());
    await store._repair();
    return store;
  }

  int unlocked(GameMode mode) {
    final raw = _prefs.get(_unlockedKey(mode));
    final value = raw is num ? raw.toInt() : 1;
    return value.clamp(1, StoryLevels.maxLevel);
  }

  Set<int> completed(GameMode mode) {
    // A restored/ migrated prefs file may hold the wrong type; treat it as
    // empty rather than throwing during build.
    final raw = _prefs.get(_completedKey(mode));
    if (raw is! String) return {};
    return raw
        .split(',')
        .where((value) => value.isNotEmpty)
        .map(int.tryParse)
        .whereType<int>()
        .where((value) => value >= 1 && value <= StoryLevels.maxLevel)
        .toSet();
  }

  int completedCount(GameMode mode) => completed(mode).length;

  bool isUnlocked(GameMode mode, int level) => level >= 1 && level <= unlocked(mode);

  bool isCompleted(GameMode mode, int level) => completed(mode).contains(level);

  /// A finished level always opens the next one, even if the app was killed
  /// between the two writes of an older build.
  Future<void> _repair() async {
    for (final mode in GameMode.values) {
      if (!StoryLevels.isStory(mode)) continue;
      final done = completed(mode);
      if (done.isEmpty) continue;
      final next = done.reduce((a, b) => a > b ? a : b) + 1;
      final target = next > StoryLevels.maxLevel ? StoryLevels.maxLevel : next;
      if (unlocked(mode) < target) await _prefs.setInt(_unlockedKey(mode), target);
    }
  }

  Future<void> complete(GameMode mode, int level) async {
    if (!StoryLevels.isStory(mode) || level < 1 || level > StoryLevels.maxLevel) return;
    final frontier = unlocked(mode);
    // Never bank a level the player has not reached (a guest can be dropped
    // into the host's level 20).
    if (level > frontier) return;
    // Unlock first, then record: a kill between the writes can only leave the
    // player one level ahead, never with a finished level still locked.
    if (level >= frontier && frontier < StoryLevels.maxLevel) {
      await _prefs.setInt(_unlockedKey(mode), frontier + 1);
    }
    final done = completed(mode)..add(level);
    await _prefs.setString(_completedKey(mode), done.join(','));
    notifyListeners();
  }

  Future<void> reset(GameMode mode) async {
    await _prefs.remove(_unlockedKey(mode));
    await _prefs.remove(_completedKey(mode));
    notifyListeners();
  }
}

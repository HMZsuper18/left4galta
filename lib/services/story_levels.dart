import '../models/game_mode.dart';
import '../models/story_level.dart';

class StoryLevels {
  static const int maxLevel = 50;
  static const List<String> chapterNames = [
    'الغابة',
    'المستنقع',
    'المدينة المهجورة',
    'المصنع',
    'الطريق للحرية',
  ];

  static final Map<GameMode, List<StoryLevel>> _cache = {};

  static bool isStory(GameMode mode) => mode == GameMode.story2 || mode == GameMode.story4;

  static List<StoryLevel> forMode(GameMode mode) {
    if (!isStory(mode)) return const [];
    return _cache.putIfAbsent(mode, () => List.generate(maxLevel, (i) => _build(mode, i + 1)));
  }

  static StoryLevel? byIndex(GameMode mode, int index) {
    final list = forMode(mode);
    if (list.isEmpty) return null;
    final clamped = index.clamp(1, maxLevel);
    return list[clamped - 1];
  }

  static StoryLevel? forConfig(GameMode mode, int level) {
    if (!isStory(mode) || level <= 0) return null;
    return byIndex(mode, level);
  }

  static StoryLevel _build(GameMode mode, int i) {
    final two = mode == GameMode.story2;
    final chapter = (i - 1) ~/ 10 + 1;
    final tier = (1 + (i - 1) ~/ 8).clamp(1, 6);
    final spawnBoost = two ? 0 : 3 + chapter;
    final seed = 1000 + i * 37 + (two ? 0 : 7000);

    if (i == maxLevel) {
      return StoryLevel(
        mode: mode,
        index: i,
        title: 'الهروب',
        chapter: 5,
        objective: StoryObjective.escape,
        waves: two ? 4 : 5,
        target: 1,
        duration: 0,
        tier: 6,
        spawnBoost: spawnBoost + 2,
        seed: seed,
      );
    }

    final pattern = (i - 1) % 10;
    StoryObjective objective;
    var waves = 0;
    var target = 0;
    var duration = 0.0;
    switch (pattern) {
      case 0:
        objective = StoryObjective.survive;
        waves = 2 + chapter;
        break;
      case 1:
        objective = StoryObjective.kill;
        target = (two ? 8 : 12) + i * (two ? 1 : 2);
        break;
      case 2:
        objective = StoryObjective.collect;
        target = (two ? 4 : 6) + chapter;
        break;
      case 3:
        objective = StoryObjective.survive;
        waves = 3 + chapter;
        break;
      case 4:
        objective = StoryObjective.reach;
        duration = 4.0 + chapter;
        break;
      case 5:
        objective = StoryObjective.defend;
        duration = (two ? 35.0 : 45.0) + chapter * (two ? 6 : 8);
        target = (two ? 800 : 1200) + i * (two ? 18 : 26);
        break;
      case 6:
        objective = StoryObjective.kill;
        target = (two ? 12 : 18) + i * (two ? 1 : 2);
        break;
      case 7:
        objective = StoryObjective.collect;
        target = (two ? 6 : 9) + chapter;
        break;
      case 8:
        objective = StoryObjective.survive;
        waves = 4 + chapter;
        break;
      default:
        objective = StoryObjective.defend;
        duration = (two ? 40.0 : 50.0) + chapter * (two ? 7 : 9);
        target = (two ? 900 : 1350) + i * (two ? 20 : 28);
        break;
    }

    return StoryLevel(
      mode: mode,
      index: i,
      title: '${chapterNames[chapter - 1]} $i',
      chapter: chapter,
      objective: objective,
      waves: waves,
      target: target,
      duration: duration,
      tier: tier,
      spawnBoost: spawnBoost,
      seed: seed,
    );
  }
}

import 'game_mode.dart';

enum StoryObjective { survive, kill, collect, reach, defend, boss, escape }

class StoryLevel {
  const StoryLevel({
    required this.mode,
    required this.index,
    required this.title,
    required this.chapter,
    required this.objective,
    required this.waves,
    required this.target,
    required this.duration,
    required this.tier,
    required this.spawnBoost,
    required this.seed,
  });

  final GameMode mode;
  final int index;
  final String title;
  final int chapter;
  final StoryObjective objective;
  final int waves;
  final int target;
  final double duration;
  final int tier;
  final int spawnBoost;
  final int seed;

  bool get isFinale => index == 50;
  bool get isBoss => objective == StoryObjective.boss || objective == StoryObjective.escape;

  String get objectiveText {
    switch (objective) {
      case StoryObjective.survive:
        return 'اصمد $waves موجات';
      case StoryObjective.kill:
        return 'اقتل $target زومبي';
      case StoryObjective.collect:
        return 'اجمع $target إمدادات';
      case StoryObjective.reach:
        return 'اوصل للمخرج واصمد ${duration.round()} ثواني';
      case StoryObjective.defend:
        return 'دافع عن المولد ${duration.round()} ثانية';
      case StoryObjective.boss:
        return 'اقتل بوستر امبوستر';
      case StoryObjective.escape:
        return 'اهرب من الغابة';
    }
  }

  String get objectiveShort {
    switch (objective) {
      case StoryObjective.survive:
        return 'اصمد $waves موجات';
      case StoryObjective.kill:
        return 'اقتل $target';
      case StoryObjective.collect:
        return 'اجمع $target';
      case StoryObjective.reach:
        return 'المخرج';
      case StoryObjective.defend:
        return 'دافع ${duration.round()}ث';
      case StoryObjective.boss:
        return 'الزعيم';
      case StoryObjective.escape:
        return 'الهروب';
    }
  }
}

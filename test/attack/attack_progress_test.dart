// Regression tests for campaign-progress seams. Each test asserts the
// behaviour the app must have; on the current tree the A1/A2/A3/A4 tests fail
// and are expected to pass once the defects are fixed.
//
// Reproducer background: progress lives in two shared_preferences keys per
// mode (story_completed_*, story_unlocked_*) written in separate awaits.
import 'package:flutter_test/flutter_test.dart';
import 'package:left4galta/models/game_mode.dart';
import 'package:left4galta/services/progress_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('A1 a level above the unlocked range is never banked as completed', () async {
    // Reproducer: guest joins the host's level 20 while only level 1 is
    // unlocked. ProgressStore.complete(20) currently stores {20}.
    // Correct: completed levels can never exceed the unlocked frontier.
    SharedPreferences.setMockInitialValues({});
    final progress = await ProgressStore.load();
    expect(progress.unlocked(GameMode.story2), 1);

    await progress.complete(GameMode.story2, 20);

    final unlocked = progress.unlocked(GameMode.story2);
    final beyond = progress.completed(GameMode.story2).where((level) => level > unlocked);
    expect(
      beyond,
      isEmpty,
      reason: 'level(s) $beyond stored as completed while only level $unlocked is unlocked',
    );
  });

  test('A2 an interrupted save never leaves the next level locked', () async {
    // Reproducer: kill the app between the completed write and the unlocked
    // write (ProgressStore.complete). Stored state: levels 1..5 done, unlock 5.
    // Correct: a completed level implies the next level is open, on load.
    SharedPreferences.setMockInitialValues({
      'story_unlocked_story2': 5,
      'story_completed_story2': '1,2,3,4,5',
    });
    final progress = await ProgressStore.load();

    expect(progress.isCompleted(GameMode.story2, 5), isTrue);
    expect(
      progress.unlocked(GameMode.story2),
      greaterThanOrEqualTo(6),
      reason: 'level 5 is completed but level 6 is still locked after a partial save',
    );
  });

  test('A3 wrong-typed completed value is recovered, not a crash', () async {
    // Reproducer: a migrated/restored prefs file holds an int where the
    // completed list is expected. Current code throws TypeError in build.
    SharedPreferences.setMockInitialValues({'story_completed_story2': 5});
    final progress = await ProgressStore.load();

    expect(
      () => progress.completed(GameMode.story2),
      returnsNormally,
      reason: 'a corrupt completed value must fall back to empty, not throw',
    );
    expect(progress.completed(GameMode.story2), isEmpty);
  });

  test('A4 wrong-typed unlocked value falls back to the safe default', () async {
    // Reproducer: unlocked stored as a string ('all'). Current code throws.
    SharedPreferences.setMockInitialValues({'story_unlocked_story2': 'all'});
    final progress = await ProgressStore.load();

    expect(
      () => progress.unlocked(GameMode.story2),
      returnsNormally,
      reason: 'a corrupt unlocked value must fall back to level 1, not throw',
    );
    expect(progress.unlocked(GameMode.story2), 1);
  });

  test('A5 garbage completed lists are filtered (already correct)', () async {
    SharedPreferences.setMockInitialValues({'story_completed_story2': 'x,1,,999,-2, 3'});
    final progress = await ProgressStore.load();
    expect(progress.completed(GameMode.story2), {1, 3});
  });

  test('A6 out-of-range complete calls are no-ops (already correct)', () async {
    SharedPreferences.setMockInitialValues({});
    final progress = await ProgressStore.load();
    await progress.complete(GameMode.story2, 0);
    await progress.complete(GameMode.story2, 51);
    await progress.complete(GameMode.pvp2v2, 3);
    expect(progress.completed(GameMode.story2), isEmpty);
    expect(progress.unlocked(GameMode.story2), 1);
  });

  test('A7 stored unlock values are clamped to 1..50 (already correct)', () async {
    SharedPreferences.setMockInitialValues({'story_unlocked_story2': 999});
    expect((await ProgressStore.load()).unlocked(GameMode.story2), 50);
    SharedPreferences.setMockInitialValues({'story_unlocked_story2': -5});
    expect((await ProgressStore.load()).unlocked(GameMode.story2), 1);
  });
}

// 30-minute simulation soak + tick-cost measurement (2026-12-08).
// ignore_for_file: avoid_print
//
// Runs the real GameSimulation headlessly at 60 Hz. The soak deliberately
// leaves one screamer alive: its summon ability is the game's own code path,
// so the horde it produces is a reachable production state, not a synthetic
// one. G13 asserts the horde stays bounded; the measurement also records tick
// cost, RSS, and snapshot size so the network/perf impact is quantified.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:left4galta/game/arena.dart';
import 'package:left4galta/game/simulation.dart';
import 'package:left4galta/models/game_mode.dart';
import 'package:left4galta/models/match_config.dart';
import 'package:left4galta/models/weapon_data.dart';
import 'package:left4galta/models/zombie_data.dart';
import 'package:left4galta/net/snapshot_codec.dart';
import 'package:left4galta/services/game_data.dart';
import 'package:left4galta/services/story_levels.dart';

void loadData() {
  final weapons = jsonDecode(File('assets/data/weapons.json').readAsStringSync()) as List;
  for (final item in weapons) {
    final w = WeaponData.fromJson((item as Map).cast<String, dynamic>());
    GameData.instance.weapons[w.id] = w;
  }
  final zombies = jsonDecode(File('assets/data/zombies.json').readAsStringSync()) as List;
  for (final item in zombies) {
    final z = ZombieData.fromJson((item as Map).cast<String, dynamic>());
    GameData.instance.zombies[z.id] = z;
  }
}

MatchConfig configFor(GameMode mode, int level, {int players = 4}) {
  final story = StoryLevels.byIndex(mode, level)!;
  return MatchConfig(
    mode: mode,
    solo: true,
    seed: story.seed,
    roomCode: '1234',
    matchType: 'none',
    matchLimit: 0,
    players: const [],
    assignments: [
      for (var i = 0; i < players; i++)
        MatchAssignment(
          id: i + 1,
          team: 0,
          name: 'P${i + 1}',
          members: [
            {'peer': i + 1, 'role': 'full'},
          ],
        ),
    ],
    hostId: 1,
    level: level,
  );
}

GameSimulation simulation(int level, int players) {
  final config = configFor(GameMode.story2, level, players: players);
  return GameSimulation(
    config: config,
    arena: ArenaGenerator.generate(
      seed: config.seed,
      mode: config.mode.wire,
      pawnCount: config.assignments.length,
      pvp: false,
    ),
    localId: 1,
  );
}

bool allFinite(GameSimulation sim) {
  for (final p in sim.state.players.values) {
    if (!p.pos.dx.isFinite || !p.pos.dy.isFinite || !p.aim.dx.isFinite || !p.aim.dy.isFinite || !p.hp.isFinite) {
      return false;
    }
  }
  for (final z in sim.state.zombies.values) {
    if (!z.pos.dx.isFinite || !z.pos.dy.isFinite || !z.hp.isFinite) return false;
  }
  return true;
}

({int frames, int bytes, double encodeMs}) snapshotCost(GameSimulation sim) {
  final watch = Stopwatch()..start();
  final snapshot = sim.state.toSnapshot();
  final json = jsonEncode(snapshot);
  final frames = SnapshotCodec.encode(snapshot, 1);
  watch.stop();
  return (frames: frames.length, bytes: utf8.encode(json).length, encodeMs: watch.elapsedMicroseconds / 1000);
}

void main() {
  setUpAll(loadData);

  test('G13 a living screamer cannot grow the horde without bound (30-minute soak)', () {
    final sim = simulation(47, 4);
    sim.state.zombies.clear();
    for (var i = 0; i < 27; i++) {
      sim.spawnZombie('normal', const Offset(700, 400), 6, 47);
    }
    sim.spawnZombie('screamer', const Offset(300, 300), 6, 47);
    expect(sim.state.zombies.length, 28);
    final rssStart = ProcessInfo.currentRss;

    GameSimulation.debugInvincible = true;
    addTearDown(() => GameSimulation.debugInvincible = false);

    const ticks = 60 * 60 * 30; // 30 minutes at 60 Hz
    var maxZombies = sim.state.zombies.length;
    var minZombies = sim.state.zombies.length;
    var nanIncidents = 0;
    var windowTicks = 0;
    var windowMicros = 0;
    final total = Stopwatch()..start();

    for (var t = 1; t <= ticks; t++) {
      final tickWatch = Stopwatch()..start();
      sim.update(1 / 60);
      tickWatch.stop();
      windowMicros += tickWatch.elapsedMicroseconds;
      windowTicks++;

      maxZombies = math.max(maxZombies, sim.state.zombies.length);
      minZombies = math.min(minZombies, sim.state.zombies.length);

      if (t % 600 == 0 && !allFinite(sim)) nanIncidents++;
      if (t % 3600 == 0) {
        final rss = ProcessInfo.currentRss;
        print('t=${t ~/ 3600}min zombies=${sim.state.zombies.length} '
            'peak=$maxZombies avgTick=${(windowMicros / windowTicks / 1000).toStringAsFixed(2)}ms '
            'rss=${(rss / (1024 * 1024)).toStringAsFixed(1)}MB');
        windowTicks = 0;
        windowMicros = 0;
      }
    }
    total.stop();

    final cost = snapshotCost(sim);
    final rssEnd = ProcessInfo.currentRss;
    print('SOAK END zombies=${sim.state.zombies.length} peak=$maxZombies min=$minZombies '
        'wall=${(total.elapsedMilliseconds / 1000).toStringAsFixed(1)}s '
        'avgTick=${(total.elapsedMicroseconds / ticks / 1000).toStringAsFixed(3)}ms');
    print('SNAPSHOT bytes=${cost.bytes} frames=${cost.frames} encode=${cost.encodeMs.toStringAsFixed(2)}ms');
    print('RSS start=${(rssStart / (1024 * 1024)).toStringAsFixed(1)}MB '
        'end=${(rssEnd / (1024 * 1024)).toStringAsFixed(1)}MB '
        'growth=${((rssEnd - rssStart) / (1024 * 1024)).toStringAsFixed(1)}MB');

    expect(nanIncidents, 0, reason: 'simulation produced non-finite player/zombie state $nanIncidents times');
    expect(
      sim.state.zombies.length,
      lessThanOrEqualTo(40),
      reason: 'a single living screamer grew the horde to ${sim.state.zombies.length} '
          '(peak $maxZombies) in 30 minutes; the wave cap is 24',
    );
  }, timeout: const Timeout(Duration(minutes: 10)));

  test('tick cost at the authored horde cap (28 zombies, 10 minutes)', () {
    final sim = simulation(47, 4);
    sim.state.zombies.clear();
    for (var i = 0; i < 28; i++) {
      sim.spawnZombie(i.isEven ? 'normal' : 'brute', const Offset(700, 400), 6, 47);
    }
    GameSimulation.debugInvincible = true;
    addTearDown(() => GameSimulation.debugInvincible = false);

    const ticks = 60 * 60 * 10;
    final samples = <int>[];
    final total = Stopwatch()..start();
    for (var t = 0; t < ticks; t++) {
      final watch = Stopwatch()..start();
      sim.update(1 / 60);
      watch.stop();
      samples.add(watch.elapsedMicroseconds);
    }
    total.stop();
    samples.sort();
    final avg = total.elapsedMicroseconds / ticks / 1000;
    final p99 = samples[(samples.length * .99).floor()] / 1000;
    final max = samples.last / 1000;
    final cost = snapshotCost(sim);
    print('HORDE28 ticks=$ticks avg=${avg.toStringAsFixed(3)}ms p99=${p99.toStringAsFixed(3)}ms '
        'max=${max.toStringAsFixed(3)}ms zombies=${sim.state.zombies.length}');
    print('HORDE28 snapshot bytes=${cost.bytes} frames=${cost.frames} encode=${cost.encodeMs.toStringAsFixed(2)}ms');

    expect(allFinite(sim), isTrue, reason: 'non-finite state at the authored horde cap');
    expect(sim.state.zombies.length, lessThanOrEqualTo(40));
    expect(avg, lessThan(16.6), reason: 'average tick ${avg.toStringAsFixed(2)}ms exceeds the 60 Hz budget');
  }, timeout: const Timeout(Duration(minutes: 5)));
}

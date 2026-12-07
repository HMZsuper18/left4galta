import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:left4galta/game/match_session.dart';
import 'package:left4galta/models/game_mode.dart';
import 'package:left4galta/models/match_config.dart';
import 'package:left4galta/services/app_lifecycle.dart';
import 'package:left4galta/services/audio_service.dart';
import 'package:left4galta/services/settings_store.dart';

class RecordingBackend implements SoundBackend {
  final List<(String, double)> played = [];

  @override
  Future<void> preload(List<String> assets) async {}

  @override
  Future<void> play(String asset, double volume) async => played.add((asset, volume));
}

MatchConfig configFor({int players = 1}) => MatchConfig(
      mode: GameMode.story2,
      solo: true,
      seed: 77,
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
      level: 1,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    AudioService.instance.disable();
    AudioService.instance.resetThrottle();
  });

  test('settings round-trip keeps volumes and mute', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = await SettingsStore.load();
    expect(settings.masterVolume, closeTo(.8, .001));
    expect(settings.muted, isFalse);

    await settings.update(master: .4, sfx: .35, muted: true);

    final reloaded = await SettingsStore.load();
    expect(reloaded.masterVolume, closeTo(.4, .001));
    expect(reloaded.sfxVolume, closeTo(.35, .001));
    expect(reloaded.muted, isTrue);
    expect(AudioService.instance.muted, isTrue);
    expect(AudioService.instance.master, closeTo(.4, .001));
  });

  test('mute silences every effect, unmute restores', () async {
    final backend = RecordingBackend();
    final audio = AudioService.instance;
    await audio.init(backend, master: 1, sfx: 1);
    expect(audio.available, isTrue);

    audio.play(Sfx.uiClick);
    audio.resetThrottle();
    audio.play(Sfx.shotFor('ak47'));
    expect(backend.played.length, 2);

    audio.configure(muted: true);
    audio.resetThrottle();
    audio.play(Sfx.uiClick);
    audio.play(Sfx.zombieDeath);
    expect(backend.played.length, 2, reason: 'a muted bus must not reach the backend');

    audio.configure(muted: false);
    audio.resetThrottle();
    audio.play(Sfx.pickup);
    expect(backend.played.length, 3);
    expect(backend.played.last.$2, greaterThan(0));
  });

  test('volume 0 is silent, master scales the play gain', () async {
    final backend = RecordingBackend();
    final audio = AudioService.instance;
    await audio.init(backend, master: 1, sfx: .5);
    audio.play(Sfx.reload);
    expect(backend.played.single.$2, closeTo(.5, .01));

    audio.configure(master: 0);
    audio.resetThrottle();
    audio.play(Sfx.reload);
    expect(backend.played.length, 1);
  });

  test('background pauses the host tick and resume restores it', () async {
    final session = MatchSession(
      config: configFor(),
      isHost: true,
      host: '',
      udpPort: 49700,
      localId: 1,
    );
    await session.start();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final running = session.state.tick;
    expect(running, greaterThan(0));

    session.setPaused(true);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    final frozen = session.state.tick;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(session.state.tick, frozen, reason: 'a paused match must not simulate');

    session.setPaused(false);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(session.state.tick, greaterThan(frozen));

    await session.stop();
    session.dispose();
  });

  test('host pause travels to the guest snapshot', () async {
    final host = MatchSession(
      config: configFor(players: 2),
      isHost: true,
      host: '',
      udpPort: 49701,
      localId: 1,
    );
    host.setPaused(true);
    expect(host.state.toSnapshot()['pz'], 1);

    final guest = MatchSession(
      config: configFor(players: 2),
      isHost: false,
      host: '127.0.0.1',
      udpPort: 49701,
      localId: 2,
    );
    expect(guest.state.hostPaused, isFalse);
    guest.state.applySnapshot(host.state.toSnapshot());
    expect(guest.state.hostPaused, isTrue, reason: 'guest must render the host-paused banner');

    host.setPaused(false);
    guest.state.applySnapshot(host.state.toSnapshot());
    expect(guest.state.hostPaused, isFalse);

    host.dispose();
    guest.dispose();
  });

  test('lifecycle only pauses on a real background, never on transient focus loss', () {
    AppLifecycle.update(AppLifecycleState.inactive);
    expect(AppLifecycle.inBackground.value, isFalse, reason: 'notification shade must not freeze a match');
    AppLifecycle.update(AppLifecycleState.paused);
    expect(AppLifecycle.inBackground.value, isTrue);
    AppLifecycle.update(AppLifecycleState.resumed);
    expect(AppLifecycle.inBackground.value, isFalse);
  });
}

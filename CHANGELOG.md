# Changelog

All notable changes to this project are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project intends to follow
[Semantic Versioning](https://semver.org/spec/v2.0.0.html) from 1.0.0 onward. Before 1.0.0, minor
versions may change player-visible behaviour and save data.

Version numbers match `pubspec.yaml` (`version:` = name+code, where the code becomes Android
versionCode). History starts at 0.2.0: earlier local iterations were not tracked.

## [Unreleased]

### Added

- Galta Arcade icon kit (chunky cream/ink icons) for pause, interact, reload, fire, settings,
  back and close, plus a frame-cropped weapon thumbnail widget.
- Game-feel regression suite: stick origin, multi-touch, aim authority, auto-reload, semi-auto
  cadence, pickup lifetime and snapshot ordering.
- Opt-in frame probe (`--dart-define=PERF_PROBE=true`) that logs real Flutter frame timings,
  because screen recording drops unchanged frames on the test tablet.

### Fixed

- Controls: the joystick now floats to the pointer-down point instead of measuring from a fixed
  corner; full speed arrives at the visual rim; a 14% dead zone; pointer moves no longer rebuild
  the whole control Stack; action buttons react on pointer-down; pause resume is instant.
- Rotation: local aim is applied every frame on host and guest, with light guest position
  prediction; a guest no longer waits for the 15 Hz snapshot to turn.
- Shooting and reloading: an empty magazine auto-reloads while the trigger is held; semi-autos
  fire once per push; a completely dry weapon falls back to the knife; the gun no longer vanishes
  after its last round; a reload progress bar appears above the vitals.
- Weapons: interacting with nothing no longer drops the equipped gun; dropped weapons keep their
  loaded rounds and five spare magazines, never expire, and are consumed when picked up; death
  drops the weapon for a partner; map pickups are spread around the arena instead of a row
  through the solo spawn.
- Performance: floor and walls are baked into one image; character sprites are pre-scaled to
  128/160 px and weapons to 96 px; the alive horde is capped at 40; audio effects are throttled.

### Changed

- Actor size is normalised by the visible body, not the square canvas. The player now draws at
  about 44 dp of body thickness (was 29 dp) and zombies scale from their radius, so a runner no
  longer reads as a token.
- HUD ammo shows loaded rounds, a magazine glyph and the spare count; the loaded count turns
  orange at zero and the magazine glyph red at zero spares.
- Weapon thumbnails get an ink rim, so a pale gun no longer disappears on the cream slot.
- Pickups: thicker cream rim, a faint amber ground pool and 19 dp height.
- Thumbs: the move pad uses four fat arrows and a solid hub; the crosshair is heavier; a magazine
  glyph was added; the local player gets a cream ring under the feet for co-op.
- Zombies flash white for 0.12 s on a hit, so shots connect visibly.
- Auto-fire is now persisted with the other settings.
- Audio: one small low-latency SoundPool per clip instead of a new MediaPlayer per hit. A horde
  fight used to create and drop a player for every shot and hit, leaking AudioTrack threads and
  adding platform-channel work to the UI thread. Combat voices are capped at 12 per second and
  each clip at one play per 55 ms.
- Simulation: shot effects are ticked and removed in place instead of rebuilding the effect list
  every step, and the horde loop reuses one scratch list instead of allocating a snapshot list
  60 times a second.
- Renderer: Android now runs Skia instead of Impeller's GLES backend. On the PowerVR test tablet
  the same scene measured 10.9-12.5 ms of frame work on Skia against 19.7-20.9 ms on Impeller.
- Simulation speed: the host steps by real elapsed time, clamped to 50 ms, once per timer tick
  instead of replaying up to six fixed steps under jank.
- Android: activity locked to landscape and marked non-resizable.

### Notes

- The GPL covers the source code only; art, audio and fonts keep their own status, and several
  asset groups still need documented provenance. See `THIRD_PARTY_NOTICES.md`.
- Play/F-Droid listing text is drafted but not yet added under `fastlane/`.

## [0.2.0] — pre-release

### Added

- Four modes: story co-op for 2 and 4 players, PvP 1v1 and 2v2.
- 50-level story campaign across five chapters (forest, swamp, abandoned city, factory, road to
  freedom) with survive, kill, collect, reach, defend and escape objectives.
- LAN lobby: host a room, join by four-digit code, QR scan or discovered-room list; WebSocket
  lobby on the local network with no cloud dependency.
- Solo control on one device, or duo mode splitting movement and aiming across two devices.
- Eight weapons and sixteen zombie types, loaded from `assets/data/`.
- Arabic RTL interface with the Cairo font, landscape-only immersive layout.
- Local persistence of settings (volumes, aim sensitivity, joystick size and opacity) and story
  progress.
- Unit and widget tests for story generation, level selection and mode player counts.

### Known issues

- Release APKs are debug-signed and not distributable.
- `applicationId` (`com.left4galta.game.flutter`) does not match the namespace
  (`com.left4galta.game`).
- Art, audio and font provenance is not documented in the repository; see
  `THIRD_PARTY_NOTICES.md`.

[Unreleased]: https://example.invalid/left4galta/compare/v0.2.0...HEAD
[0.2.0]: https://example.invalid/left4galta/releases/tag/v0.2.0

<!-- The two links above are placeholders. Replace example.invalid with the repository URL once a
     remote exists, otherwise delete both links and keep the headings. -->

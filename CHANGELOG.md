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
  128/160 px and weapons to 96 px; the alive horde is capped at 40; audio effects are throttled;
  player and zombie draw sizes increased.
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

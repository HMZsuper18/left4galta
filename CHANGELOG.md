# Changelog

All notable changes to this project are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project intends to follow
[Semantic Versioning](https://semver.org/spec/v2.0.0.html) from 1.0.0 onward. Before 1.0.0, minor
versions may change player-visible behaviour and save data.

Version numbers match `pubspec.yaml` (`version:` = name+code, where the code becomes Android
versionCode). History starts at 0.2.0: earlier local iterations were not tracked.

## [Unreleased]

### Added

- Repository hygiene: `LICENSE` (GPL-3.0-or-later), `THIRD_PARTY_NOTICES.md`, rewritten
  `README.md`, `CHANGELOG.md` and a hardened `.gitignore` that keeps keystores, local SDK paths,
  `.env` files and distribution artifacts out of version control.
- Initial tracked history; `pubspec.lock` committed for the application.
- Release keystore configuration via `android/key.properties` (stored outside version control).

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

# Left 4 Galta — ليفت فور جلطة

Arabic co-op zombie survival for Android. Two to four players share one LAN room — no accounts,
no cloud server, no internet play. Four modes: story co-op for 2 or 4, and PvP 1v1 and 2v2.

> Pre-release: version 0.2.0+2. Release builds are currently signed with the debug key, so they
> are for sideloading and testing only.

## Requirements

- Flutter 3.47.x stable (Dart 3.13.1 — matches the `sdk: ^3.13.1` constraint)
- JDK 17
- Android SDK with platform 24 or newer (`minSdk = 24`)
- A physical Android device for LAN testing; two devices for multiplayer

The Linux desktop target builds for quick UI work, but LAN advertising and discovery are
Android-only (`android/app/src/main/kotlin/com/left4galta/game/LanPlugin.kt`). Do not expect
room discovery on desktop.

## Build and run

```bash
flutter pub get
flutter run -d <device-id>          # debug build on a connected device
flutter test                        # unit and widget tests
flutter build apk --release         # debug-signed, sideload only
flutter build apk --release --split-per-abi
```

`android/local.properties` is generated locally by Flutter and is not committed.

### Release signing (not done yet)

`android/app/build.gradle.kts` still sets `signingConfig = signingConfigs.getByName("debug")` for
the release build. Before any store upload, add a `key.properties`-driven release config and keep
`key.properties` and the keystore out of git (already covered by `.gitignore`).

## Playing over LAN

1. Both devices join the same Wi-Fi network.
2. One device creates a room and picks a mode.
3. The second device joins with the four-digit room code, scans the QR code, or picks the room
   from the discovered list.
4. The host starts the match once the required number of players is in the room.

Control is full on one device (solo), or split between two devices in duo mode: one device moves,
the other aims. Joining needs the camera permission for QR scanning; the app requests it only
when you open the scanner.

The lobby is a WebSocket server bound to the local network (`lib/net/lobby_server.dart`, port 4243
onward). Nothing is sent off-device. Recent Android versions also ask for nearby-Wi-Fi and
local-network permissions before discovery works.

## Story progression

50 generated levels across five chapters (الغابة، المستنقع، المدينة المهجورة، المصنع، الطريق
للحرية), with objectives that rotate between survive, kill, collect, reach and defend. The final
level is an escape. Progress is stored on the device with `shared_preferences`; settings are
stored the same way.

## Project layout

| Path | Contents |
|---|---|
| `lib/game/` | Arena, match rules, session and simulation |
| `lib/net/` | WebSocket lobby server and client |
| `lib/services/` | LAN, settings, progress, story levels, room controller |
| `lib/models/` | Room, match config, weapons, zombies, modes |
| `lib/ui/screens/` | Home, lobby, join, game, level select, settings, help, QR scanner |
| `assets/data/` | `weapons.json` (8 weapons), `zombies.json` (16 zombie types) |
| `tools/generate_app_icon.py` | Regenerates the launcher icons and splash images |
| `test/` | Story campaign, level select and game-mode tests |

## Development launch flags

`lib/dev_launch.dart` parses launch arguments for automated runs and demos:

`--auto-host=<story2|story4|pvp2v2|pvp1v1>`, `--auto-join-ip=`, `--auto-join-code=`,
`--room-code=`, `--auto-start`, `--duo`, `--level=<n>`, `--level-select=<n>`,
`--escape=<choice>`, `--auto-retry`, `--auto-win`, `--auto-next`, `--invincible`.

These are test hooks, not part of the shipped user flow.

## Licence

The source code is licensed under the GNU GPL-3.0-or-later; see `LICENSE`.

The GPL covers the code only. Art, audio and fonts are third-party or unconfirmed works and are
**not** licensed under the GPL: `THIRD_PARTY_NOTICES.md` lists each group with its own status, and
several asset groups currently have no confirmed licence. As a result this repository is not yet
redistributable as a whole. The Cairo font is under the SIL Open Font License 1.1; its `OFL.txt`
still has to be added at `assets/fonts/OFL.txt`.

## بالعربية

لعبة بقاء تعاونية عربية ضد الزومبي، من لاعبين لـ٤ لاعبين على نفس شبكة الواي فاي، بدون حسابات
أو سيرفر. الأنماط: قصة تعاونية (٢ أو ٤)، و١ ضد ١، و٢ ضد ٢.

للتشغيل: ثبّت Flutter 3.47 وJDK 17، ثم `flutter pub get` و`flutter run`. الاختبارات:
`flutter test`. البناء: `flutter build apk --release` (موقّع بمفتاح التطوير حاليًا، للتجربة فقط).

إنشاء الغرفة يتم من جهاز، والانضمام بكود الغرفة أو مسح QR أو من قائمة الغرف المكتشفة. التحكم
كامل على جهاز واحد، أو مقسوم بين جهازين في نمط الثنائي: جهاز يحرّك وجهاز يصوّب.

# tiQ — Think It. Queue It.

A voice-first, offline-first personal management app built with Flutter:
reminders, alarms, tasks, calendar, expenses and habits, managed by speaking naturally.

## What works now
- **Voice capture:** tap the mic and speak. Native speech-to-text on Android and iOS, with no bundled model. tiQ keeps listening through pauses and ignores background noise and far voices.
- **Understanding:** an offline parser turns speech into commands, for example *"Remind me to call Rahul tomorrow at 10"* → `Reminder · Call Rahul · Tomorrow 10:00 AM`. When a value is missing, tiQ asks a question.
- **Preview only:** tiQ does not save or schedule anything yet.

## Setup
The Flutter version is pinned with [FVM](https://fvm.app) in `.fvmrc`.

```sh
fvm install            # installs the pinned Flutter SDK
fvm flutter pub get
fvm flutter run        # or: fvm flutter run -d <device-id>
```

The app asks for microphone and speech recognition permission on first use.
After a change to native code (`packages/tiq_speech`), stop the app and run it again: hot restart does not reload native code.

## Checks
```sh
fvm flutter analyze    # strict mode, must show no issues
fvm flutter test       # unit, widget and parser golden tests

# Every change is checked on both platforms
fvm flutter build apk --debug
fvm flutter build ios --simulator --debug
```

Run the changed flow on both an Android device and an iOS device or simulator (`fvm flutter devices` lists them).

- **Parser golden set:** `test/core/nlu/command_parser_golden_test.dart`. Add each sentence that tiQ gets wrong here first, then fix the parser.
- **Break tests:** `test/break/`, written by the `app-breaker` agent.

## Logs
Debug builds write tagged, coloured logs: `[tiQ] 18:05:38.212 ✓ VOICE    Listening`.

```sh
adb logcat -s tiQ flutter   # Android: Dart and native logs
```

Release builds write no logs.

## Brand assets
The logo, app icons and splash images are in `assets/logo/` (SVG sources and PNGs). After you change them, regenerate the outputs:

```sh
fvm dart run flutter_launcher_icons        # app icons
fvm flutter test tool/render_splash_images_test.dart  # splash PNGs from the TiqLogo painter
fvm dart run flutter_native_splash:create  # native splash
```

The native splash images are rendered from the same painter as the Flutter splash, so the two are pixel-identical: the user sees one screen, not two. Do not edit them by hand. iOS caches the launch screen: delete and reinstall the app to see a change.

## Docs
| File | Contents |
|---|---|
| [CONTEXT.md](CONTEXT.md) | Architecture, decisions, status |
| [CHANGELOG.md](CHANGELOG.md) | Changes per branch |
| [CLAUDE.md](CLAUDE.md) | Rules for AI agents working on this repo |

# tiQ — Think It. Queue It.

A voice-first, offline-first personal management app built with Flutter:
reminders, tasks, calendar, expenses and habits, managed by speaking naturally.

## Setup

The Flutter version is pinned with [FVM](https://fvm.app) in `.fvmrc`.

```sh
fvm install            # installs the pinned Flutter SDK
fvm flutter pub get
fvm flutter run
```

## Brand assets

Logo, app icons and splash images live in `assets/logo/` (SVG sources + PNGs).

Regenerate after changing them:

```sh
fvm dart run flutter_launcher_icons        # app icons
fvm dart run flutter_native_splash:create  # native splash
```

## Checks

```sh
fvm flutter analyze
fvm flutter test
```

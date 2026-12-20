# Changelog

One entry per branch, newest first. Add yours before you ask to push.

## feat/design-tokens
- One file for all colours, fonts and text styles: `lib/brand/tiq_theme.dart`. It replaces 22 inline text styles and 7 hard-coded greys. The look did not change.
- `CLAUDE.md`: new "Decide together" rules. AI agents ask before every real decision and list the decisions they took alone.
- `docs/improvements/design/`: 4 design plans (haptics, text scale cap, no Material tap effects, spring bottom sheet). Not yet applied to the app.
- `.claude/skills/`: `flutter-improve-design` and `flutter-ui-essentials` skills, pinned in `skills-lock.json`.

## fix/single-splash-screen
- One screen at launch: the native splash images are rendered from the `TiqLogo` painter, so they match the Flutter splash exactly. Android 12+ logo was 164.5 dp, now 168 dp.
- Android: the window behind Flutter is ink, not white (no white flash in light mode).
- Light status bar icons on the native splash (iOS and Android), the same as in the app.

## feat/parser-logging-noise (open PR)
- Offline command parser: alarms, reminders, tasks, events, expenses/income, habits, queries. Asks a question when a value is missing. "tiQ understood" preview in the voice sheet.
- Central logger `Log.*`: red `[tiQ]` tag, one colour per level. Uncaught errors are logged.
- Fix: Android voice capture stuck on "Getting ready" (on-device recogniser silent). Added a 3 s fallback and a 10 s guard.
- Noise: background sound and far voices no longer keep listening open. Background segments are dropped. iOS noise suppression.
- Strict analyzer rules. Added `CLAUDE.md`, `CONTEXT.md`, `CHANGELOG.md` and the `app-breaker` agent. README updated.

## feat/voice-to-text (PR #1, merged)
- Native speech-to-text plugin `tiq_speech` (Android and iOS, no model). Tap to talk.
- Keeps listening through pauses and joins the parts into sentences. The pause length depends on the sentence.

## onboarding
- tiQ logo, app icon, animated splash and home screen. Flutter pinned with FVM. `.gitignore` added.

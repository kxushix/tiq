# Changelog

One entry per branch, newest first. Add yours before you ask to push.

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

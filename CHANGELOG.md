# Changelog

One entry per branch, newest first. Add yours before you ask to push.

## feat/local-db
- Local database with Drift (SQLite), offline on the phone. Schema v1, frozen in `drift_schemas/`.
- Three layers: `captures` (what the user said) → `interpretations` (intent, typed JSON payload, question, the line shown) + `assumptions` → items (`reminders`, `alarms`, `tasks`, `events`, `transactions`, `habits`, `habit_logs`).
- Strict schema: NOT NULL, CHECK (no blank text, amount > 0, `yyyy-MM-dd` days, RRULE, allowed enum values), UNIQUE, foreign keys on. Hard deletes.
- Save in the voice sheet stores the capture and carries out each command in one transaction. Home shows the queue from the database, with what tiQ understood.
- `ParsedCommand` has an `intent`, also when tiQ asks a question first.
- English only: the Hinglish word list is removed. Indian English stays (₹, lakh, crore). Speech recognition always uses `en-IN`, not the phone's language.
- Fix: "1,00,00,000" was read as ₹100. Indian and international digit grouping now work for every size.
- Fixes from `app-breaker`: "I finished the art" no longer completes "Start the gym plan" (whole words); `%`/`_` are not wildcards; no crash when Save returns after Home closed; emoji-only text asks a question; blank text with tabs/newlines and impossible days (2026-02-30) are refused.

## feat/design-tokens (PR #3, merged)
- One file for all colours, fonts and text styles: `lib/brand/tiq_theme.dart`. It replaces 22 inline text styles and 7 hard-coded greys. The look did not change.
- `CLAUDE.md`: new "Decide together" rules. AI agents ask before every real decision and list the decisions they took alone.
- `docs/improvements/design/`: 4 design plans (haptics, text scale cap, no Material tap effects, spring bottom sheet). Not yet applied to the app.
- `.claude/skills/`: `flutter-improve-design` and `flutter-ui-essentials` skills, pinned in `skills-lock.json`.

## fix/single-splash-screen
- One screen at launch: the native splash images are rendered from the `TiqLogo` painter, so they match the Flutter splash exactly. Android 12+ logo was 164.5 dp, now 168 dp.
- Android: the window behind Flutter is ink, not white (no white flash in light mode).
- Light status bar icons on the native splash (iOS and Android), the same as in the app.

## feat/parser-logging-noise (PR #2, merged)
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

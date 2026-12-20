# tiQ: project context

**tiQ ("Think It. Queue It.")**: a voice-first, offline-first personal manager for reminders, alarms, tasks, calendar, expenses and habits. It targets Indian users who speak **English** (₹, lakh, crore, Indian digit grouping).

## Stack
- Flutter 3.50.3, pinned with FVM (`.fvmrc`). Run everything with `fvm flutter …`.
- `material_ui`, `flutter_bloc` (Cubits), `RepositoryProvider` for services.
- Local plugin `packages/tiq_speech`: native speech-to-text through Pigeon.
  - Android: `SpeechRecognizer`.
  - iOS: `SFSpeechRecognizer` + `AVAudioEngine`.
  - No ML model is bundled.

## Architecture
```
voice → tiq_speech (native) → VoiceCaptureCubit (pauses, VoiceGate, Endpointer)
      → TranscriptFormatter → CommandParser (normalize → time → intent → slots)
      → ParsedCommand (intent, command | question, assumptions) → UI preview
      → Save → QueueCubit → CaptureRepository → Drift (SQLite)
```
| Path | Purpose |
|---|---|
| `lib/core/speech/` | `SpeechService`, `Endpointer` (pause length), `VoiceGate` (noise), `TranscriptFormatter` |
| `lib/core/nlu/` | `Command` types, `Normalizer`, `TimeParser`, `Vocabulary`, `CommandParser`, `CommandDescriber` |
| `lib/core/db/` | Drift schema (`tables.dart`), `TiqDatabase`, `CommandCodec` (Command ↔ JSON), `CaptureRepository` (save + apply, `watchQueue`) |
| `lib/features/queue/` | `QueueCubit`: the home list, live from the database |
| `lib/core/logging/` | `Log.d/i/s/w/e`, `TiqBlocObserver` |
| `lib/features/voice_capture/` | Voice sheet, Cubit, "tiQ understood" panel |
| `lib/brand/tiq_theme.dart` | **Design tokens:** all colours, fonts, text styles, `ThemeData` |
| `lib/brand/tiq_brand.dart`, `lib/screens/` | Logo painter, splash, home |
| `test/core/nlu/command_parser_golden_test.dart` | Sentence → expected result. Add real failures here first. |

## Decisions
- **The core works without an LLM.** The rule-based parser is deterministic and offline. An LLM can come later as an optional layer.
- **English only.** No Hindi or Hinglish words, no Hindi script. Indian English stays: ₹, rupees, lakh, crore, 1,00,000. The recogniser always listens in English (India) `en-IN` (`NativeSpeechService.english`), never the phone's language.
- **Ask, do not guess.** When a required value is missing, tiQ asks a question. Each assumption it makes is shown to the user.
- **Money in integer paise.** Repeats are stored as RRULE strings. All time logic takes an injected `now`.
- **Android:** if the on-device recogniser stays silent for 3 s, tiQ falls back to the system recogniser. Samsung phones need this.
- **Noise:** `VoiceGate` uses an adaptive noise floor and a near-voice rule (70% of the user's peak). Thresholds are estimates; tune them with real logs.
- **Database:** captures → interpretations (+ assumptions) → items. The schema is strict (CHECK, UNIQUE, foreign keys). The intent is stored as a column; the command as versioned JSON written only by `CommandCodec`. Hard deletes. A schema change raises `schemaVersion`, adds a migration step, then runs `fvm dart run drift_dev make-migrations`.
- Logs are off in release builds, because they contain what the user said.

## Status
- Done:
  - Brand, splash, icon.
  - Voice capture with pauses.
  - Command parser.
  - Logging, noise handling.
  - Local database (Drift); Save stores and applies commands.
- Not done:
  - Real alarm and notification scheduling.
  - Answering questions ("How much did I spend?"), and answering tiQ's own questions.
  - Edit, delete, confirm and undo in the UI.
- Not tested on a device yet: the Samsung fallback, the noise thresholds.

## Workflow
- Remote: `git@github-personal:kxushix/tiq.git` (personal account `kxushix`). `gh` is a work account: do not use it. Open PRs from a prefilled compare link.
- Checks: `fvm flutter analyze` (strict) and `fvm flutter test`.
- Generated code: `fvm dart run build_runner build` after a change to `lib/core/db/`.
- Device logs: `adb logcat -s tiQ flutter`.

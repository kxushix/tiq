# tiQ: project context

**tiQ ("Think It. Queue It.")**: a voice-first, offline-first personal manager for reminders, alarms, tasks, calendar, expenses and habits. It targets Indian users (₹, Hinglish).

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
      → ParsedCommand (command | question + assumptions) → UI preview
```
| Path | Purpose |
|---|---|
| `lib/core/speech/` | `SpeechService`, `Endpointer` (pause length), `VoiceGate` (noise), `TranscriptFormatter` |
| `lib/core/nlu/` | `Command` types, `Normalizer`, `TimeParser`, `Vocabulary`, `CommandParser`, `CommandDescriber` |
| `lib/core/logging/` | `Log.d/i/s/w/e`, `TiqBlocObserver` |
| `lib/features/voice_capture/` | Voice sheet, Cubit, "tiQ understood" panel |
| `lib/brand/tiq_theme.dart` | **Design tokens:** all colours, fonts, text styles, `ThemeData` |
| `lib/brand/tiq_brand.dart`, `lib/screens/` | Logo painter, splash, home |
| `test/core/nlu/command_parser_golden_test.dart` | Sentence → expected result. Add real failures here first. |

## Decisions
- **The core works without an LLM.** The rule-based parser is deterministic and offline. An LLM can come later as an optional layer.
- **Ask, do not guess.** When a required value is missing, tiQ asks a question. Each assumption it makes is shown to the user.
- **Money in integer paise.** Repeats are stored as RRULE strings. All time logic takes an injected `now`.
- **Android:** if the on-device recogniser stays silent for 3 s, tiQ falls back to the system recogniser. Samsung phones need this.
- **Noise:** `VoiceGate` uses an adaptive noise floor and a near-voice rule (70% of the user's peak). Thresholds are estimates; tune them with real logs.
- Logs are off in release builds, because they contain what the user said.

## Status
- Done:
  - Brand, splash, icon.
  - Voice capture with pauses.
  - Command parser (preview only).
  - Logging, noise handling.
- Not done:
  - Storage (DB).
  - Real alarm and notification scheduling.
  - Saving parsed commands.
  - Confirm and undo.
- Not tested on a device yet: the Samsung fallback, the noise thresholds.

## Workflow
- Remote: `git@github-personal:kxushix/tiq.git` (personal account `kxushix`). `gh` is a work account: do not use it. Open PRs from a prefilled compare link.
- Checks: `fvm flutter analyze` (strict) and `fvm flutter test`.
- Device logs: `adb logcat -s tiQ flutter`.

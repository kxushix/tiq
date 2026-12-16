# tiq_speech

Speech-to-text for tiQ with the speech recognisers built into the OS.
No model is bundled or downloaded.

| | Android | iOS |
|---|---|---|
| Engine | `SpeechRecognizer` | `SFSpeechRecognizer` |
| Offline | Android 12+ on-device recogniser, else system default (may use network) | On-device when the language supports it |
| Punctuation | Android 13+ (`EXTRA_ENABLE_FORMATTING`) where supported | iOS 16+ (`addsPunctuation`) |
| Pauses | Recogniser restarts after each pause; text sent as `SpeechSegment` | Transcript resets and self-ended tasks are sent as `SpeechSegment`; a new task continues |
| Vocabulary hints | `EXTRA_BIASING_STRINGS` (Android 13+, on-device) | `contextualStrings` |
| Ends the session | `stopListening()`, `cancel()` or max duration (default 60 s) | same |

**Pauses never end a session.** The caller decides when the user is done
(tiQ uses `Endpointer` in `lib/core/speech/endpointer.dart`) and calls
`stopListening()`.

Events arrive on one stream in this order:
`SpeechStarted` → `SpeechLevel` / `SpeechPartial` / `SpeechSegment` … →
`SpeechFinal` **or** `SpeechFailure` → `SpeechEnded`.

`SpeechFinal.text` holds only the last segment (it can be empty); join it
with the `SpeechSegment`s that came before.

The API is generated with Pigeon from `pigeon/messages.dart`:

```sh
fvm dart run pigeon --input pigeon/messages.dart
```

# tiq_speech

Speech-to-text for tiQ with the speech recognisers built into the OS.
No model is bundled or downloaded.

| | Android | iOS |
|---|---|---|
| Engine | `SpeechRecognizer` | `SFSpeechRecognizer` |
| Offline | Android 12+ on-device recogniser, else system default (may use network) | On-device when the language supports it |
| Punctuation | Android 13+ (`EXTRA_ENABLE_FORMATTING`) where supported | iOS 16+ (`addsPunctuation`) |
| Stops on silence | Yes (by the OS) | Yes (by this plugin: 2 s pause, 6 s with no speech, 60 s max) |

Events arrive on one stream in this order:
`SpeechStarted` → `SpeechLevel` / `SpeechPartial` … → `SpeechFinal` **or** `SpeechFailure` → `SpeechEnded`.

The API is generated with Pigeon from `pigeon/messages.dart`:

```sh
fvm dart run pigeon --input pigeon/messages.dart
```

# Fix: Taps, saves and errors happen in silence

> Follow the steps in order. Run every check. If anything in "STOP if"
> happens, stop and report instead of improvising.

- **Link**: https://flutterpro.design/details/md/haptic-feedback
- **Needs new dependency**: `haptic_feedback: ^1.0.0`. Flutter's own `HapticFeedback` has only generic impacts; this package adds the iOS-style success, warning and error patterns, and emulates them on Android. Version 1.0.0 needs Android built-in Kotlin, so step 1 switches it on (already tested: Android and iOS both build, all tests pass).

## Why

The mic, the Save button and the result moments have no clear feel in the hand. Today the voice sheet uses three generic impacts, and the most important moment, saving a thought, has none. Give each key moment its own subtle haptic: a light tap when the mic is pressed, success when a thought is saved, a warning when permission is missing, an error when recognition fails.

## Where

```properties
# android/gradle.properties:5 — current
# This builtInKotlin flag was added by the Flutter template
android.builtInKotlin=false
```

```dart
// lib/features/voice_capture/presentation/voice_capture_sheet.dart:1 — current
import 'package:flutter/services.dart';
```

```dart
// lib/features/voice_capture/presentation/voice_capture_sheet.dart:48 — current
  void _onStateChange(BuildContext context, VoiceCaptureState s) {
    switch (s.status) {
      case VoiceCaptureStatus.listening:
        HapticFeedback.mediumImpact();
      case VoiceCaptureStatus.result:
        HapticFeedback.lightImpact();
        _editor.text = s.resultText;
        // Logs what tiQ understood once; the live preview does not log.
        const CommandParser().parse(
          s.resultText,
          now: DateTime.now(),
          log: true,
        );
      case VoiceCaptureStatus.error:
        HapticFeedback.heavyImpact();
      default:
        break;
    }
  }
```

```dart
// lib/features/voice_capture/presentation/voice_capture_sheet.dart:68 — current
  void _save() {
    final text = _editor.text.trim();
    if (text.isEmpty) return;
    if (text != context.read<VoiceCaptureCubit>().state.resultText.trim()) {
      Log.i('Voice', 'Saved with edits: "$text"');
    } else {
      Log.s('Voice', 'Saved');
    }
    Navigator.of(context).pop(text);
  }
```

```dart
// lib/features/voice_capture/presentation/voice_capture_sheet.dart:515 — current (MicButton, used in the sheet and on the home screen)
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: widget.busy ? null : widget.onPressed,
```

## The fix

The article's `HapticsHelper`, adapted to tiQ's rules: it catches failures and logs them with `Log.w`, so a missing plugin (tests, desktop) or a refused vibration never breaks a tap. Calls from non-async code use `unawaited(...)`, because the project's lints (`discarded_futures`) reject a dropped future.

Mapping (from the article's pairings):

| Moment | Haptic |
|---|---|
| Mic pressed (start, stop, open the sheet from home) | `light` |
| Recognition result appears | `light` |
| Thought saved | `success` |
| Microphone permission missing | `warning` |
| Recognition failed | `error` |

The old `mediumImpact` on "listening" is removed: the mic press already gives `light`, and two haptics for one tap feel noisy.

## Steps

1. In `android/gradle.properties`, change the line `android.builtInKotlin=false` to `android.builtInKotlin=true`. Leave the comment line above it and `android.newDsl=false` unchanged.
2. Run `fvm flutter pub add haptic_feedback`. Confirm `pubspec.yaml` now lists `haptic_feedback: ^1.0.0` under `dependencies:`.
3. Create `lib/core/ui/haptics_helper.dart` with exactly this content:

```dart
import 'package:haptic_feedback/haptic_feedback.dart';

import '../logging/log.dart';

/// One place for haptics, so the `canVibrate` check is not repeated.
///
/// Which type where:
/// - success: a thought is saved
/// - warning: something needs the user (permission missing)
/// - error: recognition failed
/// - light: a tap that starts or stops something, a sheet opens
class HapticsHelper {
  HapticsHelper._();

  static bool? _canVibrate;

  static Future<void> _vibrate(HapticsType type) async {
    try {
      _canVibrate ??= await Haptics.canVibrate();
      if (_canVibrate ?? false) {
        await Haptics.vibrate(type);
      }
    } on Exception catch (e) {
      // No plugin (tests, desktop) or the OS refused: never break a tap.
      _canVibrate = false;
      Log.w('Haptics', 'Haptics off', e);
    }
  }

  static Future<void> success() => _vibrate(HapticsType.success);
  static Future<void> warning() => _vibrate(HapticsType.warning);
  static Future<void> error() => _vibrate(HapticsType.error);
  static Future<void> light() => _vibrate(HapticsType.light);
  static Future<void> medium() => _vibrate(HapticsType.medium);
  static Future<void> heavy() => _vibrate(HapticsType.heavy);
  static Future<void> selection() => _vibrate(HapticsType.selection);
}
```

4. In `lib/features/voice_capture/presentation/voice_capture_sheet.dart`:
   - Replace the line `import 'package:flutter/services.dart';` with `import 'dart:async';` followed by one blank line (`dart:async` imports go first). `services.dart` is not used anywhere else in this file.
   - Add `import '../../../core/ui/haptics_helper.dart';` directly after `import '../../../core/speech/speech_service.dart';`.
5. In the same file, replace `_onStateChange` with:

```dart
  void _onStateChange(BuildContext context, VoiceCaptureState s) {
    switch (s.status) {
      case VoiceCaptureStatus.result:
        unawaited(HapticsHelper.light());
        _editor.text = s.resultText;
        // Logs what tiQ understood once; the live preview does not log.
        const CommandParser().parse(
          s.resultText,
          now: DateTime.now(),
          log: true,
        );
      case VoiceCaptureStatus.error:
        unawaited(HapticsHelper.error());
      case VoiceCaptureStatus.permissionDenied:
        unawaited(HapticsHelper.warning());
      default:
        break;
    }
  }
```

6. In `_save()`, insert `unawaited(HapticsHelper.success());` on its own line directly before `Navigator.of(context).pop(text);`.
7. In `MicButton`, replace `onTap: widget.busy ? null : widget.onPressed,` with:

```dart
                  onTap: widget.busy
                      ? null
                      : () {
                          unawaited(HapticsHelper.light());
                          widget.onPressed();
                        },
```

8. Run `fvm dart format lib/core/ui/haptics_helper.dart lib/features/voice_capture/presentation/voice_capture_sheet.dart`.

## Check it

- `fvm flutter analyze` → `No issues found!`
- `grep -c "android.builtInKotlin=true" android/gradle.properties` → `1`
- `grep -c "haptic_feedback:" pubspec.yaml` → `1`
- `grep -c "HapticFeedback\." lib/features/voice_capture/presentation/voice_capture_sheet.dart` → `0`
- `grep -c "HapticsHelper\." lib/features/voice_capture/presentation/voice_capture_sheet.dart` → `5`
- `fvm flutter test` → all tests pass.
- `fvm flutter build apk --debug` and `fvm flutter build ios --simulator --debug` both succeed (Android proves the built-in Kotlin switch works with the `tiq_speech` plugin).
- On a real phone (the simulator has no haptics): tap the mic, speak, tap Save. Each step is felt.

## Don't touch

- `packages/tiq_speech/android/build.gradle.kts` and `android/app/build.gradle.kts`: they already use `kotlin { compilerOptions { … } }` and do not apply `kotlin-android`, so they need no change for built-in Kotlin.
- `android.newDsl=false` in `android/gradle.properties`.
- `HomeScreen`: the mic there gets its haptic from `MicButton`; do not add a second one.
- No other new dependencies. No refactors, renames, or cleanups beyond the fix.

## STOP if

- The code at any location in "Where" doesn't match the quoted excerpt.
- `fvm flutter pub add haptic_feedback` resolves a version other than 1.x.
- The Android build fails after step 1 (for example a Kotlin plugin error from a dependency).
- A check fails twice.

## When you're done

Tell the developer that the key moments in tiQ now have a feel: a light tap on the mic, a success buzz when a thought is saved, and distinct warning and error buzzes when something goes wrong. To feel it, on a real phone tap the mic, speak a sentence and tap Save.

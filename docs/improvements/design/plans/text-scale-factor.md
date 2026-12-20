# Fix: Very large system text breaks layouts

> Follow the steps in order. Run every check. If anything in "STOP if"
> happens, stop and report instead of improvising.

- **Link**: https://flutterpro.design/details/md/text-scale-factor
- **Needs new dependency**: none

## Why

Some users set their phone's text size very large. tiQ uses that size without limit, so at high scales the 52 px headline and the voice sheet do not fit, and the layout overflows. Respect the user's choice, but cap it at 110%. This was tested: at a 200% system setting, capped to 110%, every screen fits on 360×640 and 375×667.

## Where

```dart
// lib/main.dart:59 — current
      child: MaterialApp(
        title: TiqBrand.name,
        debugShowCheckedModeBanner: false,
        theme: TiqTheme.dark,
        home: const SplashScreen(),
      ),
```

## The fix

```dart
// target
      child: MaterialApp(
        title: TiqBrand.name,
        debugShowCheckedModeBanner: false,
        theme: TiqTheme.dark,
        // Respect the user's larger text, but cap it at 110% so layouts
        // do not overflow.
        builder: (context, child) {
          final MediaQueryData mediaQueryData = MediaQuery.of(context);

          return MediaQuery(
            data: mediaQueryData.copyWith(
              textScaler: mediaQueryData.textScaler.clamp(maxScaleFactor: 1.1),
            ),
            child: child!,
          );
        },
        home: const SplashScreen(),
      ),
```

## Steps

1. In `lib/main.dart`, directly after the line `        theme: TiqTheme.dark,`, insert the `builder:` block shown in "The fix" (the comment and the whole `builder: (context, child) { … },`).
2. Create `test/text_scale_test.dart` with exactly this content:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tiq/core/speech/speech_service.dart';
import 'package:tiq/main.dart';
import 'package:tiq/screens/home_screen.dart';

import 'support/fake_speech_service.dart';

/// The phone is set to 200% text on a small screen (360×640): tiQ caps it at 110%
/// and every screen still lays out without overflow.
void main() {
  testWidgets('large system text is capped at 1.1 and nothing overflows', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final speech = FakeSpeechService();
    await tester.pumpWidget(TiqApp(speechService: speech));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);

    final scaler = MediaQuery.textScalerOf(
      tester.element(find.byType(HomeScreen)),
    );
    expect(scaler.scale(10), 11);

    // Voice sheet with a long result and the understood panel.
    await tester.tap(find.bySemanticsLabel('Start listening'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    speech.emit(SpeechStarted(onDevice: true));
    speech.emit(
      SpeechFinal(
        text: 'I spent 250 on lunch and remind me to call Rahul tomorrow at 10',
      ),
    );
    speech.emit(SpeechEnded());
    await tester.pumpAndSettle();
    expect(find.text('Save'), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    // Home with one queued item (compact headline).
    expect(find.textContaining('I spent 250'), findsOneWidget);
    // Any overflow would have thrown a FlutterError and failed the test.
  });
}
```

3. Run `fvm dart format lib/main.dart test/text_scale_test.dart`.

## Check it

- `fvm flutter analyze` → `No issues found!`
- `grep -c "maxScaleFactor: 1.1" lib/main.dart` → `1`
- `fvm flutter test test/text_scale_test.dart` → `All tests passed!`
- `fvm flutter test` → all tests pass.
- `fvm flutter build apk --debug` and `fvm flutter build ios --simulator --debug` both succeed (project rule: always both platforms).

## Don't touch

- The home screen layout. It overflows on a 320×568 screen even at 100% text. That is a separate, older bug; this plan neither causes nor fixes it. Do not test at 320×568.
- `lib/brand/tiq_theme.dart`: font sizes stay as they are.
- No new dependencies. No refactors, renames, or cleanups beyond the fix.

## STOP if

- The code at `lib/main.dart:59` doesn't match the quoted excerpt (for example, a `builder:` already exists).
- The new test fails with an overflow at 360×640.
- A check fails twice.

## When you're done

Tell the developer that tiQ now follows the phone's text size up to 110% and no further, so very large text no longer breaks the layout. To see it, set the phone's font size to maximum and open the home screen and the voice sheet.

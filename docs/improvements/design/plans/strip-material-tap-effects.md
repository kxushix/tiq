# Fix: Buttons and the mic flash a grey Material ripple

> Follow the steps in order. Run every check. If anything in "STOP if"
> happens, stop and report instead of improvising.

- **Link**: https://flutterpro.design/details/md/strip-material-tap-effects
- **Needs new dependency**: none

## Why

tiQ has its own design language (ink background, white and red pill buttons, a round mic), but its Material widgets still ripple and glow on tap. The grey splash on the red Save button and the round mic clashes with that design. Remove every Material tap effect in one place, the app theme, so all current and future widgets are clean.

## Where

The theme that every widget reads:

```dart
// lib/brand/tiq_theme.dart:145 — current
/// The app's [ThemeData]. Built from the tokens above.
abstract final class TiqTheme {
  static final dark = ThemeData(
    brightness: Brightness.dark,
    fontFamily: TiqFonts.family,
    scaffoldBackgroundColor: TiqColors.ink,
    colorScheme: const ColorScheme.dark(
      primary: TiqColors.red,
      surface: TiqColors.ink,
      onSurface: TiqColors.paper,
    ),
  );
}
```

Material widgets in use that show a tap effect today (they change through the theme; do not edit them):

```dart
// lib/features/voice_capture/presentation/voice_capture_sheet.dart:311 — OutlinedButton.icon ("Speak again")
// lib/features/voice_capture/presentation/voice_capture_sheet.dart:325 — FilledButton ("Save")
// lib/features/voice_capture/presentation/voice_capture_sheet.dart:344 — FilledButton.icon ("Open Settings")
// lib/features/voice_capture/presentation/voice_capture_sheet.dart:515 — InkWell (the mic button, also used on the home screen)
```

## The fix

The global splash properties remove the ripple from `InkWell` and every widget that uses the default ink. Material 3 buttons also draw a press overlay from their own component theme, so each component theme gets `overlayColor: transparent` too. The full set from the article is used, so widgets added later are covered as well.

```dart
// target: lib/brand/tiq_theme.dart, from the TiqTheme doc comment to the end of the file
/// The app's [ThemeData]. Built from the tokens above.
abstract final class TiqTheme {
  // tiQ has its own design language: no Material ripple, highlight or
  // press overlay on any widget. Press feedback comes from haptics.
  static final ButtonStyle _noSplash = ButtonStyle(
    overlayColor: WidgetStateProperty.all(Colors.transparent),
    splashFactory: NoSplash.splashFactory,
  );

  static final dark = ThemeData(
    brightness: Brightness.dark,
    fontFamily: TiqFonts.family,
    scaffoldBackgroundColor: TiqColors.ink,
    colorScheme: const ColorScheme.dark(
      primary: TiqColors.red,
      surface: TiqColors.ink,
      onSurface: TiqColors.paper,
    ),

    // Disable global ripple/highlight
    splashColor: Colors.transparent,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    hoverColor: Colors.transparent,
    focusColor: Colors.transparent,

    // Disable each widget's own tap effect.
    iconButtonTheme: IconButtonThemeData(style: _noSplash),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      splashColor: Colors.transparent,
    ),
    textButtonTheme: TextButtonThemeData(style: _noSplash),
    elevatedButtonTheme: ElevatedButtonThemeData(style: _noSplash),
    outlinedButtonTheme: OutlinedButtonThemeData(style: _noSplash),
    filledButtonTheme: FilledButtonThemeData(style: _noSplash),
    navigationBarTheme: NavigationBarThemeData(
      overlayColor: WidgetStateProperty.all(Colors.transparent),
    ),
    tabBarTheme: TabBarThemeData(
      overlayColor: WidgetStateProperty.all(Colors.transparent),
      splashFactory: NoSplash.splashFactory,
    ),
    checkboxTheme: CheckboxThemeData(
      overlayColor: WidgetStateProperty.all(Colors.transparent),
      splashRadius: 0,
    ),
    radioTheme: RadioThemeData(
      overlayColor: WidgetStateProperty.all(Colors.transparent),
      splashRadius: 0,
    ),
    switchTheme: SwitchThemeData(
      overlayColor: WidgetStateProperty.all(Colors.transparent),
    ),
    sliderTheme: SliderThemeData(
      overlayColor: Colors.transparent,
      overlayShape: SliderComponentShape.noOverlay,
    ),
    menuButtonTheme: MenuButtonThemeData(style: _noSplash),
    segmentedButtonTheme: SegmentedButtonThemeData(style: _noSplash),
    toggleButtonsTheme: const ToggleButtonsThemeData(
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
    ),
    searchBarTheme: SearchBarThemeData(
      overlayColor: WidgetStateProperty.all(Colors.transparent),
    ),
  );
}
```

## Steps

1. In `lib/brand/tiq_theme.dart`, replace the whole `TiqTheme` class (from the line `/// The app's [ThemeData]. Built from the tokens above.` to the closing `}` at the end of the file) with the code in "The fix".
2. Run `fvm dart format lib/brand/tiq_theme.dart`.

## Check it

- `fvm flutter analyze` → `No issues found!`
- `grep -c "NoSplash.splashFactory" lib/brand/tiq_theme.dart` → `3`
- `grep -c "filledButtonTheme: FilledButtonThemeData(style: _noSplash)" lib/brand/tiq_theme.dart` → `1`
- `grep -c "outlinedButtonTheme: OutlinedButtonThemeData(style: _noSplash)" lib/brand/tiq_theme.dart` → `1`
- `fvm flutter test` → all tests pass.
- `fvm flutter build apk --debug` and `fvm flutter build ios --simulator --debug` both succeed.

## Don't touch

- `voice_capture_sheet.dart` and `home_screen.dart`: the buttons and the `InkWell` change through the theme only. Do not add per-widget `overlayColor` or `splashFactory`.
- `TiqColors`, `TiqFonts`, `TiqText` in the same file: unchanged.
- `sliderTheme` must not be `const` (`SliderComponentShape.noOverlay` is not a constant).
- No new dependencies. No refactors, renames, or cleanups beyond the fix.

## STOP if

- The `TiqTheme` class doesn't match the quoted excerpt.
- The fix seems to require editing a widget file.
- A check fails twice.

## When you're done

Tell the developer that taps no longer show the grey Material ripple or press glow anywhere in tiQ, so buttons look like the design. To see it, open the voice sheet and press and hold Save or the mic.

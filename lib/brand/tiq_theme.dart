import 'package:material_ui/material_ui.dart';

/// tiQ's design tokens: every colour, font and text style in the app.
///
/// Use only these in widgets: no `Color(0x…)`, and no `TextStyle(…)` with
/// its own size or weight. To vary a style, start from one here:
/// `TiqText.body.copyWith(color: TiqColors.muted)`. A colour-only span
/// style (`TextStyle(color: TiqColors.red)`) is fine.
///
/// Native copies (keep in sync when ink changes):
/// - `android/app/src/main/res/values/colors.xml` (`tiq_ink`)
/// - `flutter_native_splash` colours in `pubspec.yaml`

/// Colours. tiQ is dark only.
abstract final class TiqColors {
  // Brand.
  static const ink = Color(0xFF0B0B0C); // background
  static const paper = Color(0xFFFFFFFF); // main text, logo
  static const red = Color(0xFFE5202E); // the dot: accent, errors, record

  // Greys, darkest to lightest.
  static const surface = Color(0xFF161618); // sheets, cards
  static const line = Color(0xFF242427); // card borders
  static const raised = Color(0xFF2A2A2E); // panels, idle mic
  static const outline = Color(0xFF3A3A3E); // button borders, drag handle
  static const faint = Color(0xFF5C5C62); // hints, placeholder text
  static const muted = Color(0xFF8A8A8F); // secondary text
}

/// Fonts. `null` = the platform font (SF Pro on iOS, Roboto on Android).
/// To use a custom font: add it to `pubspec.yaml` and set [family].
abstract final class TiqFonts {
  static const String? family = null;

  static const regular = FontWeight.w400;
  static const medium = FontWeight.w500;
  static const semibold = FontWeight.w600;
  static const bold = FontWeight.w700;
  static const heavy = FontWeight.w800;
}

/// Text styles, largest first.
abstract final class TiqText {
  /// Home headline "Think It. Queue It."
  static const display = TextStyle(
    fontFamily: TiqFonts.family,
    color: TiqColors.paper,
    fontSize: 52,
    height: 1.02,
    fontWeight: TiqFonts.heavy,
    letterSpacing: -1.8,
  );

  /// [display] when the queue has items.
  static const displayCompact = TextStyle(
    fontFamily: TiqFonts.family,
    color: TiqColors.paper,
    fontSize: 30,
    height: 1.02,
    fontWeight: TiqFonts.heavy,
    letterSpacing: -0.8,
  );

  /// What the user said: live transcript and result.
  static const transcript = TextStyle(
    fontFamily: TiqFonts.family,
    color: TiqColors.paper,
    fontSize: 24,
    height: 1.3,
    fontWeight: TiqFonts.semibold,
    letterSpacing: -0.3,
  );

  /// Splash tagline.
  static const tagline = TextStyle(
    fontFamily: TiqFonts.family,
    color: TiqColors.paper,
    fontSize: 17,
    fontWeight: TiqFonts.medium,
    letterSpacing: 0.4,
  );

  /// Normal reading text.
  static const body = TextStyle(
    fontFamily: TiqFonts.family,
    color: TiqColors.paper,
    fontSize: 16,
    height: 1.4,
  );

  /// Button labels.
  static const button = TextStyle(
    fontFamily: TiqFonts.family,
    fontSize: 16,
    fontWeight: TiqFonts.bold,
  );

  /// Short text in a card or row.
  static const callout = TextStyle(
    fontFamily: TiqFonts.family,
    color: TiqColors.paper,
    fontSize: 15,
  );

  /// Status line ("Listening…").
  static const label = TextStyle(
    fontFamily: TiqFonts.family,
    color: TiqColors.muted,
    fontSize: 14,
    fontWeight: TiqFonts.semibold,
    letterSpacing: 0.3,
  );

  /// Dense text in a panel line.
  static const small = TextStyle(
    fontFamily: TiqFonts.family,
    color: TiqColors.paper,
    fontSize: 14,
    height: 1.35,
  );

  /// Captions under controls ("Tap to speak").
  static const caption = TextStyle(
    fontFamily: TiqFonts.family,
    color: TiqColors.muted,
    fontSize: 13,
  );

  /// Smallest secondary text: times, notes, assumptions.
  static const footnote = TextStyle(
    fontFamily: TiqFonts.family,
    color: TiqColors.muted,
    fontSize: 12,
  );

  /// Section headings in capitals ("TIQ UNDERSTOOD").
  static const overline = TextStyle(
    fontFamily: TiqFonts.family,
    color: TiqColors.muted,
    fontSize: 11,
    fontWeight: TiqFonts.bold,
    letterSpacing: 1.2,
  );
}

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

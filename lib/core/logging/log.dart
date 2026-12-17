import 'package:flutter/foundation.dart';

enum LogLevel { debug, info, success, warning, error }

/// One log line, kept in [Log.history] for an in-app log viewer later.
class LogRecord {
  const LogRecord(this.time, this.level, this.area, this.message, [this.error]);
  final DateTime time;
  final LogLevel level;
  final String area;
  final String message;
  final Object? error;
}

/// tiQ's central log. One call, one line, one colour per level:
///
/// ```dart
/// Log.d('Parser', 'normalized: "$text"');   // grey    – details
/// Log.i('Speech', 'Listening…');            // cyan    – what is happening
/// Log.s('Voice', 'Saved');                  // green   – it worked
/// Log.w('Speech', 'No match, retrying');    // yellow  – odd, but handled
/// Log.e('Speech', 'Start failed', e, st);   // red     – something broke
/// ```
///
/// Output: `[tiQ] 22:40:12.345 ✓ VOICE    Saved`
///
/// Logs run in debug and profile builds only. Release builds print
/// nothing, because lines can contain what the user said.
abstract final class Log {
  /// Master switch. Off in release builds.
  static bool enabled = !kReleaseMode;

  /// Lines below this level are skipped.
  static LogLevel minLevel = LogLevel.debug;

  /// ANSI colours for terminals (`flutter run`). Turn off for consoles
  /// that show the escape codes as text, e.g. Xcode or Android Studio.
  static bool colors = true;

  /// Where lines go. Tests replace it.
  static void Function(String line) sink = (line) => debugPrint(line);

  /// The last [historyLimit] records, newest last.
  static final history = <LogRecord>[];
  static const historyLimit = 300;

  static void d(String area, String message) =>
      _log(LogLevel.debug, area, message);
  static void i(String area, String message) =>
      _log(LogLevel.info, area, message);
  static void s(String area, String message) =>
      _log(LogLevel.success, area, message);
  static void w(String area, String message, [Object? error]) =>
      _log(LogLevel.warning, area, message, error);
  static void e(
    String area,
    String message, [
    Object? error,
    StackTrace? stack,
  ]) => _log(LogLevel.error, area, message, error, stack);

  // ANSI codes.
  static const _reset = '\x1B[0m';
  static const _bold = '\x1B[1m';
  static const _tag = '\x1B[1;31m'; // tiQ red, bold
  static const _dim = '\x1B[90m';
  static const _colors = {
    LogLevel.debug: '\x1B[90m', // grey
    LogLevel.info: '\x1B[36m', // cyan
    LogLevel.success: '\x1B[32m', // green
    LogLevel.warning: '\x1B[33m', // yellow
    LogLevel.error: '\x1B[31m', // red
  };
  static const _icons = {
    LogLevel.debug: '·',
    LogLevel.info: 'i',
    LogLevel.success: '✓',
    LogLevel.warning: '!',
    LogLevel.error: '✗',
  };

  static void _log(
    LogLevel level,
    String area,
    String message, [
    Object? error,
    StackTrace? stack,
  ]) {
    if (!enabled || level.index < minLevel.index) return;

    final now = DateTime.now();
    history.add(LogRecord(now, level, area, message, error));
    if (history.length > historyLimit) history.removeAt(0);

    final time =
        '${_pad2(now.hour)}:${_pad2(now.minute)}:${_pad2(now.second)}.${now.millisecond.toString().padLeft(3, '0')}';
    final name = area.toUpperCase().padRight(8);
    final icon = _icons[level]!;
    final text = error == null ? message : '$message — $error';

    if (colors) {
      final c = _colors[level]!;
      sink(
        '$_tag[tiQ]$_reset $_dim$time$_reset $c$icon $_bold$name$_reset $c$text$_reset',
      );
    } else {
      sink('[tiQ] $time $icon $name $text');
    }
    if (stack != null) {
      for (final line in stack.toString().trimRight().split('\n').take(8)) {
        sink(colors ? '$_dim      $line$_reset' : '      $line');
      }
    }
  }

  static String _pad2(int n) => n.toString().padLeft(2, '0');
}

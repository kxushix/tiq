import 'package:flutter_test/flutter_test.dart';
import 'package:tiq/core/logging/log.dart';

void main() {
  late List<String> lines;

  setUp(() {
    lines = [];
    Log.enabled = true;
    Log.colors = false;
    Log.minLevel = LogLevel.debug;
    Log.sink = lines.add;
    Log.history.clear();
  });

  test('one line with tag, icon and area', () {
    Log.s('Voice', 'Saved');
    expect(
      lines.single,
      matches(RegExp(r'^\[tiQ\] \d\d:\d\d:\d\d\.\d{3} ✓ VOICE    Saved$')),
    );
  });

  test('each level has its own icon', () {
    Log.d('A', 'x');
    Log.i('A', 'x');
    Log.w('A', 'x');
    Log.e('A', 'x');
    expect(lines.map((l) => l.split(' ')[2]), ['·', 'i', '!', '✗']);
  });

  test('colours: green success, yellow warning, red error, red tiQ tag', () {
    Log.colors = true;
    Log.s('A', 'ok');
    Log.w('A', 'hmm');
    Log.e('A', 'bad');
    expect(lines[0], startsWith('\x1B[1;31m[tiQ]'));
    expect(lines[0], contains('\x1B[32m✓'));
    expect(lines[1], contains('\x1B[33m!'));
    expect(lines[2], contains('\x1B[31m✗'));
  });

  test('errors carry the error and the first stack lines', () {
    Log.e('Speech', 'Start failed', StateError('busy'), StackTrace.current);
    expect(lines.first, contains('Start failed — Bad state: busy'));
    expect(lines.length, greaterThan(1));
  });

  test('minLevel and the master switch filter lines', () {
    Log.minLevel = LogLevel.warning;
    Log.i('A', 'skipped');
    Log.w('A', 'kept');
    Log.enabled = false;
    Log.e('A', 'skipped');
    expect(lines.length, 1);
    expect(Log.history.single.message, 'kept');
  });

  test('history keeps only the newest records', () {
    for (var i = 0; i < Log.historyLimit + 10; i++) {
      Log.d('A', '$i');
    }
    expect(Log.history.length, Log.historyLimit);
    expect(Log.history.last.message, '${Log.historyLimit + 9}');
  });
}

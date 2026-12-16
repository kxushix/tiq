import 'package:flutter_test/flutter_test.dart';
import 'package:tiq/core/speech/endpointer.dart';

void main() {
  const e = Endpointer();

  group('SentenceShape.looksIncomplete', () {
    for (final text in [
      'Remind me to',
      'Remind me to.', // iOS adds a period at a pause
      'remind me',
      'I spent 250 on',
      'buy milk and',
      'set an alarm for',
      'call Rahul tomorrow at',
      'I paid,',
      'um',
    ]) {
      test(
        'unfinished: "$text"',
        () => expect(SentenceShape.looksIncomplete(text), isTrue),
      );
    }
    for (final text in [
      'Remind me to call Rahul tomorrow at 10',
      'I spent 250 on lunch.',
      'Set an alarm for 6:30',
      'How much did I spend today?',
      'Cancel my 6 AM alarm',
    ]) {
      test(
        'finished: "$text"',
        () => expect(SentenceShape.looksIncomplete(text), isFalse),
      );
    }
  });

  test('wait depends on how the text ends', () {
    expect(e.requiredSilence(''), e.noSpeechTimeout);
    expect(e.requiredSilence('Remind me to'), e.incompletePause);
    expect(e.requiredSilence('Remind me to call Rahul at 10'), e.completePause);
    expect(e.completePause < e.incompletePause, isTrue);
    expect(e.incompletePause < e.noSpeechTimeout, isTrue);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:tiq/core/speech/transcript_formatter.dart';

void main() {
  String f(String s) => TranscriptFormatter.format(s);

  test('capitalises and ends a plain statement', () {
    expect(f('i spent 250 on lunch'), 'I spent 250 on lunch.');
  });

  test('turns question-like text into a question', () {
    expect(f('how much did i spend today'), 'How much did I spend today?');
    expect(
      f('what are my plans for tomorrow'),
      'What are my plans for tomorrow?',
    );
  });

  test('keeps existing punctuation from the recogniser', () {
    expect(
      f('Remind me to call Rahul tomorrow at 10 AM.'),
      'Remind me to call Rahul tomorrow at 10 AM.',
    );
    expect(f('Did I pay rent?'), 'Did I pay rent?');
  });

  test('fixes spacing and capitals after a sentence end', () {
    expect(
      f('  i paid rent .  remind me  to call mom '),
      'I paid rent. Remind me to call mom.',
    );
  });

  test('fixes the pronoun I and contractions only', () {
    expect(f("i'm done and i'll go"), "I'm done and I'll go.");
    expect(f('buy milk in india'), 'Buy milk in india.');
  });

  test('empty input stays empty', () {
    expect(f('   '), '');
  });

  group('join (segments split by pauses)', () {
    String j(List<String> s) => TranscriptFormatter.join(s);

    test('unfinished segment continues the same sentence', () {
      expect(
        j(['Remind me to.', 'Call Rahul tomorrow at 10.']),
        'Remind me to call Rahul tomorrow at 10.',
      );
      expect(j(['i spent 250 on', 'lunch']), 'i spent 250 on lunch');
    });

    test('keeps the capital of a name after a pause', () {
      expect(
        j(['Remind me to call.', 'Rahul tomorrow.']),
        'Remind me to call Rahul tomorrow.',
      );
    });

    test('a short time tail continues the sentence', () {
      expect(
        j(['Remind me to call Rahul.', 'Tomorrow at 10.']),
        'Remind me to call Rahul tomorrow at 10.',
      );
      expect(
        j(['Pay rent.', 'Every month on the 5th.']),
        'Pay rent every month on the 5th.',
      );
    });

    test('a joining word continues the sentence', () {
      expect(
        j(['I spent 250 on lunch.', 'And 120 on travel.']),
        'I spent 250 on lunch and 120 on travel.',
      );
    });

    test('a long sentence that starts with a time word stays separate', () {
      expect(
        j(['Buy milk.', 'Tomorrow I have a meeting at 3.']),
        'Buy milk. Tomorrow I have a meeting at 3.',
      );
    });

    test('finished segment starts a new sentence', () {
      expect(
        j(['I spent 250 on lunch', 'remind me to call mom']),
        'I spent 250 on lunch. remind me to call mom',
      );
    });

    test('skips empty segments', () {
      expect(j(['', '  ', 'buy milk']), 'buy milk');
    });
  });

  test('format: removes fillers and pause artefacts', () {
    expect(f('um remind me to uh call rahul'), 'Remind me to call rahul.');
    expect(
      f('i spent 250 on lunch ,. remind me'),
      'I spent 250 on lunch. Remind me.',
    );
  });

  test('join + format: a whole paused sentence', () {
    final text = TranscriptFormatter.format(
      TranscriptFormatter.join([
        'remind me to',
        'call Rahul',
        'tomorrow at 10',
        'and buy milk',
      ]),
    );
    expect(text, 'Remind me to call Rahul tomorrow at 10 and buy milk.');
  });
}

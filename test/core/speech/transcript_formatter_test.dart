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
}

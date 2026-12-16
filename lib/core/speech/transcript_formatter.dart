/// Cleans raw speech-to-text output into a readable sentence.
///
/// Recognisers differ: iOS adds punctuation, many Android phones return
/// lower-case words with none. This makes both look the same. It only
/// fixes form (spaces, capitals, end punctuation); it never changes words.
abstract final class TranscriptFormatter {
  static const _questionStarters = {
    'what',
    'when',
    'where',
    'who',
    'whom',
    'whose',
    'why',
    'which',
    'how',
    'is',
    'are',
    'am',
    'was',
    'were',
    'do',
    'does',
    'did',
    'can',
    'could',
    'will',
    'would',
    'should',
    'shall',
    'have',
    'has',
    'any',
  };

  static String format(String raw) {
    var text = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (text.isEmpty) return text;

    // No space before punctuation: "lunch ." → "lunch."
    text = text.replaceAllMapped(RegExp(r'\s+([.,!?;:])'), (m) => m[1]!);

    // Pronoun "I" and its contractions.
    text = text.replaceAllMapped(
      RegExp(r"\bi(?=('m|'ll|'ve|'d)?\b)"),
      (m) => 'I',
    );

    // Capital letter at the start and after each sentence end.
    text = text.replaceAllMapped(
      RegExp(r'(^|[.!?]\s+)(\p{Ll})', unicode: true),
      (m) => '${m[1]}${m[2]!.toUpperCase()}',
    );

    // End punctuation.
    if (!RegExp(r'[.!?…]$').hasMatch(text)) {
      final first = RegExp(
        r'^\p{L}+',
        unicode: true,
      ).stringMatch(text)?.toLowerCase();
      text += _questionStarters.contains(first) ? '?' : '.';
    }
    return text;
  }
}

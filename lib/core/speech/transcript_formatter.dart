import 'endpointer.dart';

/// Cleans raw speech-to-text output into readable sentences.
///
/// Recognisers differ: iOS adds punctuation, many Android phones return
/// lower-case words with none, and a pause can split one sentence into
/// segments. This makes all of them look the same. It fixes form only
/// (joins, spaces, capitals, end punctuation, fillers); it never changes
/// the meaningful words.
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

  /// Words a recogniser capitalises only because they start a segment.
  static const _lowerAfterJoin = {
    ...SentenceShape.danglingWords,
    'tomorrow',
    'today',
    'tonight',
    'yesterday',
    'morning',
    'evening',
    'afternoon',
    'night',
    'please',
    'rupees',
    'rs',
    'when',
    'where',
    'which',
  };

  static final _fillers = RegExp(
    r'\b(?:u+h+m*|u+m+|e+r+m+|h+m+)\b[,.]?\s*',
    caseSensitive: false,
  );

  /// Joins pause-separated segments into one text.
  ///
  /// The next segment continues the same sentence when the previous one
  /// sounds unfinished ("Remind me to." + "Call Rahul.") or the next one
  /// starts like a continuation ("…call Rahul." + "Tomorrow at 10.").
  /// Otherwise it starts a new sentence.
  static String join(Iterable<String> segments) {
    var out = '';
    for (final raw in segments) {
      final part = raw.trim();
      if (part.isEmpty) continue;
      if (out.isEmpty) {
        out = part;
      } else if (SentenceShape.looksIncomplete(out) ||
          SentenceShape.continuesSentence(part)) {
        out =
            '${out.replaceAll(RegExp(r'[.!?]+$'), '')} ${_lowerFirstIfCommon(part)}';
      } else {
        out = RegExp(r'[.!?]$').hasMatch(out) ? '$out $part' : '$out. $part';
      }
    }
    return out;
  }

  static String format(String raw) {
    var text = raw.replaceAll(_fillers, ' ');
    text = text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (text.isEmpty) return text;

    // No space before punctuation: "lunch ." → "lunch."
    text = text.replaceAllMapped(RegExp(r'\s+([.,!?;:])'), (m) => m[1]!);
    // Pause artefacts: ",." / ".." / " ,"
    text = text
        .replaceAll(RegExp(r',+(?=[.!?])'), '')
        .replaceAll(RegExp(r'\.{2,}'), '.');
    text = text.replaceAll(RegExp(r'^[,.\s]+'), '');
    if (text.isEmpty) return text;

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
      final lastSentence = text.split(RegExp(r'(?<=[.!?])\s+')).last;
      final first = RegExp(
        r'^\p{L}+',
        unicode: true,
      ).stringMatch(lastSentence)?.toLowerCase();
      text += _questionStarters.contains(first) ? '?' : '.';
    }
    return text;
  }

  static String _lowerFirstIfCommon(String part) {
    final first = RegExp(r"^[\p{L}']+", unicode: true).stringMatch(part);
    if (first == null || first == 'I' || first.startsWith("I'")) return part;
    final isCapitalisedWord =
        (first.length > 1 || first == 'A') &&
        first[0] == first[0].toUpperCase() &&
        first.substring(1) == first.substring(1).toLowerCase();
    if (isCapitalisedWord && _lowerAfterJoin.contains(first.toLowerCase())) {
      return part[0].toLowerCase() + part.substring(1);
    }
    return part;
  }
}

/// Decides when the user has finished speaking.
///
/// A fixed silence timeout either cuts people off while they think, or
/// makes them wait after they finish. Instead, the wait depends on how the
/// text so far ends:
///
/// * sounds finished ("…tomorrow at 10")       → short wait;
/// * sounds unfinished ("remind me to call…")  → long wait;
/// * nothing said yet                          → longest wait.
///
/// Deterministic and cheap: no model, easy to test and to tune.
class Endpointer {
  const Endpointer({
    this.completePause = const Duration(milliseconds: 2000),
    this.incompletePause = const Duration(milliseconds: 4000),
    this.noSpeechTimeout = const Duration(seconds: 8),
    this.voiceLevel = 0.5,
  });

  /// Silence that ends a sentence that sounds finished.
  final Duration completePause;

  /// Silence that ends a sentence that sounds unfinished.
  final Duration incompletePause;

  /// Silence that ends a session in which nothing was said.
  final Duration noSpeechTimeout;

  /// Mic level (0–1) at or above which we treat the user as speaking,
  /// even before the recogniser shows new words.
  final double voiceLevel;

  Duration requiredSilence(String textSoFar) {
    if (textSoFar.trim().isEmpty) return noSpeechTimeout;
    return SentenceShape.looksIncomplete(textSoFar)
        ? incompletePause
        : completePause;
  }
}

/// Cheap checks on how a piece of speech ends.
abstract final class SentenceShape {
  /// Words after which a sentence almost never ends.
  static const danglingWords = {
    // Joiners and prepositions.
    'and', 'or', 'but', 'so', 'because', 'then', 'also', 'plus',
    'to', 'at', 'on', 'in', 'for', 'of', 'with', 'from', 'by', 'about',
    'into', 'onto', 'before', 'after', 'until', 'till', 'around', 'between',
    'every', 'next', 'this', 'that', 'than', 'like',
    // Articles and possessives.
    'the', 'a', 'an', 'my', 'your', 'his', 'her', 'their', 'our', 'some',
    // Verbs that need an object.
    'is', 'are', 'was', 'were', 'be', 'will', 'should', 'need', 'needs',
    'want', 'have', 'has', 'had', 'spent', 'paid', 'pay', 'received',
    'buy', 'call', 'set', 'add', 'remind', 'schedule', 'book', 'cancel',
    'change', 'move', 'update', 'delete', 'mark', 'complete', 'finish',
    // Pronouns that start a clause.
    'i', "i'm", 'we', 'it', "it's",
    // Fillers.
    'um', 'uh', 'umm', 'uhh', 'erm', 'hmm',
  };

  static const _danglingPhrases = [
    'remind me',
    'tell me',
    'how much',
    'what are',
  ];

  /// Words that join a segment to the sentence before it.
  static const _joinWords = {
    'and',
    'or',
    'but',
    'so',
    'then',
    'also',
    'plus',
    'because',
    'to',
    'at',
    'on',
    'in',
    'for',
    'of',
    'with',
    'from',
    'by',
    'about',
    'before',
    'after',
    'until',
    'till',
    'around',
    'rupees',
    'rs',
  };

  /// Time words that continue a sentence only as a short tail
  /// ("…call Rahul" + "tomorrow at 10"), not as a new one
  /// ("Tomorrow I have a meeting at 3").
  static const _timeTailWords = {
    'tomorrow',
    'today',
    'tonight',
    'yesterday',
    'morning',
    'evening',
    'afternoon',
    'night',
    'next',
    'every',
  };
  static const _maxTimeTailWords = 5;

  static final _trailingPunctuation = RegExp(r'[.!?]+$');
  static final _lastWord = RegExp(r"([\p{L}']+)$", unicode: true);

  /// True when the text sounds cut off mid-thought.
  static bool looksIncomplete(String text) {
    var t = text.trim().toLowerCase();
    if (t.isEmpty) return false;
    if (t.endsWith(',') || t.endsWith('-') || t.endsWith('…')) return true;
    // iOS adds a period at every pause, even mid-thought: ignore it.
    t = t.replaceAll(_trailingPunctuation, '').trimRight();
    if (_danglingPhrases.any(t.endsWith)) return true;
    final last = _lastWord.firstMatch(t)?.group(1);
    return last != null && danglingWords.contains(last);
  }

  /// True when [segment] reads as the rest of the previous sentence.
  static bool continuesSentence(String segment) {
    final words = segment
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[.!?,]'), '')
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return false;
    if (_joinWords.contains(words.first)) return true;
    return _timeTailWords.contains(words.first) &&
        words.length <= _maxTimeTailWords;
  }
}

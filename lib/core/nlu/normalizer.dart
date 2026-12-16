/// Turns a transcript into the canonical form the parser reads.
///
/// This is *parser* text, not display text: lower-case, digits instead of
/// number words, one spelling for each time form, no fillers. It never
/// guesses at meaning; it only makes the same thing look the same.
abstract final class Normalizer {
  static String normalize(String raw) {
    var s = raw.toLowerCase();
    s = s.replaceAll(RegExp('[’‘`´]'), "'");

    // "6 a.m." / "6 a. m." / "6am" → "6 am"
    s = s.replaceAllMapped(
      RegExp(r'(\d)\s*([ap])\.?\s?m\b\.?'),
      (m) => '${m[1]} ${m[2]}m',
    );
    s = s.replaceAllMapped(RegExp(r'\b([ap])\.\s?m\.'), (m) => '${m[1]}m');

    // Money: "₹250", "rs. 250", "inr 250" → "250 rupees"
    s = s.replaceAllMapped(
      RegExp(r'(?:₹|\brs\.?|\binr)\s*(\d[\d,]*(?:\.\d+)?)'),
      (m) => '${m[1]} rupees',
    );

    // Digit grouping: "20,000" / "1,50,000" → "20000" / "150000"
    String prev;
    do {
      prev = s;
      s = s.replaceAllMapped(
        RegExp(r'(\d),(\d{2,3})\b'),
        (m) => '${m[1]}${m[2]}',
      );
    } while (s != prev);

    // "6.30 pm" / "at 6.30" → "6:30"
    s = s.replaceAllMapped(
      RegExp(r'\b(\d{1,2})\.([0-5]\d)(?=\s?(?:am|pm)\b)'),
      (m) => '${m[1]}:${m[2]}',
    );
    s = s.replaceAllMapped(
      RegExp(r'\b(at|by|around|for) (\d{1,2})\.([0-5]\d)\b'),
      (m) => '${m[1]} ${m[2]}:${m[3]}',
    );

    // Contractions, then drop remaining apostrophes ("rahul's" → "rahuls").
    _contractions.forEach((k, v) => s = s.replaceAll(RegExp('\\b$k\\b'), v));
    s = s.replaceAll("'", '');

    // Keep letters, digits, ':' and '.' inside numbers; everything else is a space.
    s = s.replaceAll(RegExp(r'[^a-z0-9:.\s]'), ' ');
    s = s.replaceAll(RegExp(r'(?<!\d)[.:]|[.:](?!\d)'), ' ');
    s = _collapse(s);

    s = _replaceWords(s, _typos);
    s = _replacePhrases(s, _hinglish);
    s = _numberWords(s);

    // Scales: "20k", "1.5 lakh", "2 crore"
    s = s.replaceAllMapped(
      RegExp(
        r'\b(\d+(?:\.\d+)?) ?(k|thousand|lakh|lakhs|lac|lacs|crore|crores|cr)\b',
      ),
      (m) {
        final n = double.parse(m[1]!);
        final scale = switch (m[2]!) {
          'k' || 'thousand' => 1000,
          'crore' || 'crores' || 'cr' => 10000000,
          _ => 100000,
        };
        return _num(n * scale);
      },
    );

    // Money words after the number.
    s = s.replaceAll(
      RegExp(r'\b(rs|inr|bucks|rupee|rupay|rupaye|rupiya|rupiye)\b'),
      'rupees',
    );

    // Time phrases.
    s = s.replaceAllMapped(
      RegExp(r'\bhalf past (\d{1,2})\b'),
      (m) => '${m[1]}:30',
    );
    s = s.replaceAllMapped(
      RegExp(r'\bquarter past (\d{1,2})\b'),
      (m) => '${m[1]}:15',
    );
    s = s.replaceAllMapped(RegExp(r'\bquarter to (\d{1,2})\b'), (m) {
      final h = int.parse(m[1]!);
      return '${h == 1 ? 12 : h - 1}:45';
    });
    s = s.replaceAll(RegExp(r'\bhalf an hour\b'), '30 minutes');
    s = s.replaceAll(RegExp(r'\ban hour\b'), '1 hour');
    s = s.replaceAll(RegExp(r'\bnoon\b'), '12:00 pm');
    s = s.replaceAll(RegExp(r'\bmidnight\b'), '12:00 am');
    s = s.replaceAllMapped(RegExp(r'\b(\d{1,2}) ?o ?clock\b'), (m) => m[1]!);
    // "six thirty am" became "6 30 am" → "6:30 am"; "at 6 30" → "at 6:30"
    s = s.replaceAllMapped(
      RegExp(r'\b(\d{1,2}) ([0-5]\d) (am|pm)\b'),
      (m) => '${m[1]}:${m[2]} ${m[3]}',
    );
    s = s.replaceAllMapped(
      RegExp(
        r'\b(at|by|around|for) (\d{1,2}) ([0-5]\d)\b(?! (?:rupees|minutes|mins))',
      ),
      (m) => '${m[1]} ${m[2]}:${m[3]}',
    );

    // Fillers and politeness that carry no meaning.
    s = s.replaceAll(
      RegExp(r'\b(?:u+m+|u+h+m*|e+r+m+|h+m+|please|pls|plz|kindly)\b'),
      ' ',
    );
    s = s.replaceAll(
      RegExp(
        r'^\s*(?:(?:hey|hi|ok|okay) tiq\s*)?(?:can|could|would|will) you\s+',
      ),
      '',
    );
    s = s.replaceAll(RegExp(r'^\s*(?:hey|hi|ok|okay) tiq\b'), '');
    return _collapse(s);
  }

  static String _collapse(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

  static String _num(double n) =>
      n == n.roundToDouble() ? n.toInt().toString() : n.toString();

  static String _replaceWords(String s, Map<String, String> map) =>
      s.split(' ').map((w) => map[w] ?? w).join(' ');

  static String _replacePhrases(String s, Map<String, String> map) {
    for (final e in map.entries) {
      s = s.replaceAll(RegExp('\\b${e.key}\\b'), e.value);
    }
    return _collapse(s);
  }

  static const _contractions = {
    "i'm": 'i am',
    "i'll": 'i will',
    "i've": 'i have',
    "i'd": 'i would',
    "don't": 'do not',
    "doesn't": 'does not',
    "didn't": 'did not',
    "can't": 'cannot',
    "won't": 'will not',
    "what's": 'what is',
    "it's": 'it is',
    "that's": 'that is',
    "there's": 'there is',
    "let's": 'let us',
  };

  /// Typed input and recogniser slips. Whole words only.
  static const _typos = {
    'tommorow': 'tomorrow',
    'tomorow': 'tomorrow',
    'tommorrow': 'tomorrow',
    'tomarrow': 'tomorrow',
    'tmrw': 'tomorrow',
    'tmr': 'tomorrow',
    '2morrow': 'tomorrow',
    'tonite': 'tonight',
    'alaram': 'alarm',
    'alarum': 'alarm',
    'remaind': 'remind',
    'remine': 'remind',
    'reminde': 'remind',
    'wanna': 'want to',
    'gonna': 'going to',
    'gotta': 'have to',
    'everyday': 'every day',
    'groceryes': 'groceries',
    'travelling': 'travel',
    'traveling': 'travel',
  };

  /// Common Hindi/Hinglish words. Longest phrases first.
  static const _hinglish = {
    'alarm laga do': 'set alarm',
    'alarm lagao': 'set alarm',
    'alarm set karo': 'set alarm',
    'alarm set kar do': 'set alarm',
    'yaad dila dena': 'remind me',
    'yaad dila do': 'remind me',
    'yaad dilana': 'remind me',
    'yaad dilao': 'remind me',
    'kharch kiye': 'spent',
    'kharch kiya': 'spent',
    'kharcha kiya': 'spent',
    'kharcha': 'spent',
    'salary aayi': 'received salary',
    'salary aaya': 'received salary',
    'parso': 'day after tomorrow',
    'kal subah': 'tomorrow morning',
    'kal shaam': 'tomorrow evening',
    'kal raat': 'tomorrow night',
    'kal': 'tomorrow',
    'aaj': 'today',
    'subah': 'morning',
    'shaam': 'evening',
    'sham': 'evening',
    'dopahar': 'afternoon',
    'raat': 'night',
    'baje': '',
    'bajey': '',
  };

  static const _units = {
    'zero': 0,
    'one': 1,
    'two': 2,
    'three': 3,
    'four': 4,
    'five': 5,
    'six': 6,
    'seven': 7,
    'eight': 8,
    'nine': 9,
    'ten': 10,
    'eleven': 11,
    'twelve': 12,
    'thirteen': 13,
    'fourteen': 14,
    'fifteen': 15,
    'sixteen': 16,
    'seventeen': 17,
    'eighteen': 18,
    'nineteen': 19,
  };
  static const _tens = {
    'twenty': 20,
    'thirty': 30,
    'forty': 40,
    'fifty': 50,
    'sixty': 60,
    'seventy': 70,
    'eighty': 80,
    'ninety': 90,
  };
  static const _scales = {
    'thousand': 1000,
    'lakh': 100000,
    'lakhs': 100000,
    'lac': 100000,
    'crore': 10000000,
    'crores': 10000000,
  };

  /// "two hundred and fifty" → "250"; "six thirty" → "6 30" (a time is two
  /// numbers, not 36); "twenty five thousand" → "25000".
  static String _numberWords(String s) {
    final words = s.split(' ');
    final out = <String>[];
    int? current;
    var total = 0;
    String?
    last; // kind of the last number word: unit, teen, tens, hundred, scale

    void flush() {
      if (current != null || total > 0) out.add('${total + (current ?? 0)}');
      current = null;
      total = 0;
      last = null;
    }

    bool isNumberWord(String w) =>
        _units.containsKey(w) ||
        _tens.containsKey(w) ||
        w == 'hundred' ||
        _scales.containsKey(w);

    for (var i = 0; i < words.length; i++) {
      final w = words[i];
      final next = i + 1 < words.length ? words[i + 1] : '';
      final inNumber = current != null || total > 0;

      if ((w == 'a' || w == 'an') &&
          !inNumber &&
          (next == 'hundred' || _scales.containsKey(next))) {
        current = 1;
        last = 'unit';
        continue;
      }
      if (w == 'and' &&
          inNumber &&
          isNumberWord(next) &&
          (last == 'hundred' || last == 'scale')) {
        continue;
      }
      if (_units.containsKey(w)) {
        final v = _units[w]!;
        final joinsTens = last == 'tens' && v < 10;
        final afterHundredOrScale = last == 'hundred' || last == 'scale';
        if (inNumber && !joinsTens && !afterHundredOrScale) flush();
        current = (current ?? 0) + v;
        last = v < 10 ? 'unit' : 'teen';
      } else if (_tens.containsKey(w)) {
        if (inNumber && last != 'hundred' && last != 'scale') flush();
        current = (current ?? 0) + _tens[w]!;
        last = 'tens';
      } else if (w == 'hundred') {
        current = (current ?? 1) * 100;
        last = 'hundred';
      } else if (_scales.containsKey(w) && inNumber) {
        total += (current ?? 1) * _scales[w]!;
        current = null;
        last = 'scale';
      } else {
        flush();
        out.add(w);
      }
    }
    flush();
    return out.join(' ');
  }
}

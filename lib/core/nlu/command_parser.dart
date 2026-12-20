import '../logging/log.dart';
import 'command.dart';
import 'command_describer.dart';
import 'normalizer.dart';
import 'time_parser.dart';
import 'vocabulary.dart';

/// Rule-based understanding: text → typed [Command]s.
///
/// Deterministic, offline and instant. It handles one or more requests in
/// one sentence, resolves dates against [now], and asks a question rather
/// than guess when something required is missing.
class CommandParser {
  const CommandParser();

  /// Stored with every interpretation. Raise it when the parser changes
  /// what it understands, so old rows can be told apart.
  static const version = 1;

  /// The question for text tiQ cannot place at all.
  static const notUnderstood =
      'I am not sure what to do with that. Can you say it another way?';

  ///
  /// With [log], each step is written to the tiQ log. The live preview
  /// re-parses on every key press, so it passes `log: false`.
  List<ParsedCommand> parse(
    String text, {
    required DateTime now,
    bool log = false,
  }) {
    final sw = Stopwatch()..start();
    if (log) Log.i(_area, 'Parsing "$text"');
    final results = <ParsedCommand>[];
    for (final sentence in _sentences(text)) {
      final normalized = Normalizer.normalize(sentence);
      if (normalized.isEmpty) continue;
      if (log) Log.d(_area, 'normalized: "$normalized"');
      final cased = _capitalisedWords(sentence);
      for (final part in _splitRequests(normalized)) {
        final intent = classify(part);
        final parts = intent == Intent.taskCreate ? _splitTasks(part) : [part];
        for (final p in parts) {
          final parsed = _restoreCase(_build(intent, p, now), cased);
          if (log) _logResult(intent, p, parsed, now);
          results.add(parsed);
        }
      }
    }
    if (log) {
      final questions = results.where((r) => r.needsClarification).length;
      final summary =
          '${results.length - questions} command(s), $questions question(s) in ${sw.elapsedMicroseconds / 1000} ms';
      if (results.isEmpty) {
        Log.w(
          _area,
          'Nothing understood in ${sw.elapsedMicroseconds / 1000} ms',
        );
      } else if (questions > 0) {
        Log.w(_area, summary);
      } else {
        Log.s(_area, summary);
      }
    }
    return results;
  }

  static const _area = 'Parser';

  static void _logResult(
    Intent intent,
    String part,
    ParsedCommand p,
    DateTime now,
  ) {
    final command = p.command;
    if (command == null) {
      Log.w(_area, '${intent.name} ← "$part" → asks: ${p.question}');
    } else {
      Log.s(
        _area,
        '${intent.name} ← "$part" → ${CommandDescriber.describe(command, now)}',
      );
    }
    for (final a in p.assumptions) {
      Log.d(_area, '  assumed: $a');
    }
  }

  // ---- Casing -----------------------------------------------------------------

  /// Words the user (or recogniser) wrote with a capital letter, except at
  /// the start of a sentence: usually names ("Rahul", "Flutter").
  static Map<String, String> _capitalisedWords(String sentence) {
    final words = RegExp(r"[A-Za-z][A-Za-z']*").allMatches(sentence).toList();
    return {
      for (var i = 1; i < words.length; i++)
        if (RegExp(r'^[A-Z]').hasMatch(words[i][0]!) && words[i][0] != 'I')
          words[i][0]!.toLowerCase().replaceAll("'", ''): words[i][0]!
              .replaceAll("'", ''),
    };
  }

  static String _recase(String text, Map<String, String> cased) =>
      text.replaceAllMapped(
        RegExp(r'[A-Za-z]+'),
        (m) => cased[m[0]!.toLowerCase()] ?? m[0]!,
      );

  static ParsedCommand _restoreCase(
    ParsedCommand p,
    Map<String, String> cased,
  ) {
    if (cased.isEmpty || p.command == null) return p;
    final c = p.command!;
    final Command fixed = switch (c) {
      CreateReminder() => CreateReminder(
        title: _recase(c.title, cased),
        at: c.at,
        repeat: c.repeat,
      ),
      CreateTask() => CreateTask(
        title: _recase(c.title, cased),
        due: c.due,
        dueHasTime: c.dueHasTime,
      ),
      CreateEvent() => CreateEvent(
        title: _recase(c.title, cased),
        start: c.start,
      ),
      CompleteTask() => CompleteTask(query: _recase(c.query, cased)),
      CreateAlarm() => CreateAlarm(
        at: c.at,
        repeat: c.repeat,
        label: c.label == null ? null : _recase(c.label!, cased),
      ),
      _ => c,
    };
    return ParsedCommand(
      intent: p.intent,
      source: p.source,
      command: fixed,
      question: p.question,
      assumptions: p.assumptions,
    );
  }

  // ---- Splitting ------------------------------------------------------------

  /// Sentences, keeping "6 a.m." and "1.5" in one piece.
  static Iterable<String> _sentences(String text) => text
      .replaceAllMapped(
        RegExp(r'\b([ap])\.\s?m\.', caseSensitive: false),
        (m) => '${m[1]}m',
      )
      .split(RegExp(r'(?<=[.!?])\s+|\n+'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty);

  static const _requestStarts =
      r'(?:remind|set|wake|cancel|delete|turn off|add|create|schedule|book|'
      r'i spent|spent|i paid|paid|i bought|i received|received|i got|i earned|'
      r'i completed|i finished|i did|i went|i have a|i have an|i need to|i have to|'
      r'what|how much|show|tell me|do i)';

  /// "I spent 250 on lunch and remind me to call Rahul" → two requests.
  static List<String> _splitRequests(String s) => s
      .split(
        RegExp(
          '\\s+(?:and then|and also|and|then|also)\\s+(?=$_requestStarts\\b)',
        ),
      )
      .where((p) => p.trim().isNotEmpty)
      .toList();

  static const _taskVerbs =
      r'(?:buy|call|email|mail|text|message|pay|book|submit|finish|send|clean|'
      r'pick up|collect|renew|fix|check|prepare|write|read|complete|visit|meet)';

  /// "finish my project tomorrow and submit the report on friday" → two
  /// tasks. "buy milk and eggs" stays one.
  static List<String> _splitTasks(String s) =>
      s.split(RegExp('\\s+(?:and then|and|then)\\s+(?=$_taskVerbs\\b)'));

  // ---- Intent ---------------------------------------------------------------

  static bool _has(String s, String pattern) => RegExp(pattern).hasMatch(s);

  static const _amount =
      r'(?<![:\d])\b\d+(?:\.\d+)?\b(?! ?(?:minutes?|mins?|hours?|hrs?|days?|am|pm|times|people|kg|km)\b)(?!:)';

  Intent classify(String s) {
    final isQuestion = _has(
      s,
      r'^(?:how much|how many|what|whats|which|show|list|tell me|do i|did i|am i|any)\b',
    );
    if (isQuestion) {
      if (_has(s, r'\b(?:spend|spent|spending|expenses?|cost)\b')) {
        return Intent.querySpending;
      }
      if (_has(s, r'\b(?:tasks?|pending|to do|todo|to dos)\b')) {
        return Intent.queryTasks;
      }
      if (_has(
        s,
        r'\b(?:plans?|schedule|agenda|meetings?|events?|calendar|do i have|busy|free)\b',
      )) {
        return Intent.queryPlan;
      }
    }
    if (_has(
          s,
          r'\b(?:cancel|delete|remove|turn off|switch off|disable|stop)\b',
        ) &&
        _has(s, r'\balarms?\b')) {
      return Intent.alarmCancel;
    }
    if (_has(s, r'\b(?:alarm|wake me|wake up)\b')) return Intent.alarmCreate;
    if (_has(s, r'\b(?:remind|reminder|do not let me forget)\b')) {
      return Intent.reminderCreate;
    }

    final hasAmount = _has(s, _amount);
    // A past-tense money verb is an expense even without an amount: then
    // tiQ asks "How much?" instead of guessing.
    final spentVerb = _has(s, r'^(?:i )?(?:spent|paid|bought|purchased)\b');
    if ((hasAmount &&
            _has(
              s,
              r'\b(?:spent|paid|bought|spend|expense|gave|purchased)\b',
            )) ||
        spentVerb) {
      return Intent.expenseAdd;
    }
    if (_has(s, r'\b(?:received|got|earned|credited|income|salary)\b') &&
        hasAmount) {
      return Intent.incomeAdd;
    }
    final habit = Vocabulary.match(Vocabulary.habits, s);
    if (habit != null &&
        _has(
          s,
          r'\b(?:completed|finished|done|did|went|had|drank|walked|ran|read|meditated|exercised|worked out)\b',
        )) {
      return Intent.habitDone;
    }
    if (_has(
      s,
      r'^(?:i )?(?:completed|finished|am done with|done with|mark)\b',
    )) {
      return Intent.taskComplete;
    }
    if (_has(
          s,
          r'\b(?:meeting|appointment|interview|call with|dinner with|lunch with|party|event|class|session)\b',
        ) &&
        !TimeParser.extract(s).isEmpty) {
      return Intent.eventCreate;
    }
    if (_has(
          s,
          '^(?:i need to|i have to|need to|have to|i must|i should|add (?:a )?task|todo|to do|$_taskVerbs)\\b',
        ) ||
        _has(s, r'\b(?:need to|have to)\b')) {
      return Intent.taskCreate;
    }
    return Intent.unknown;
  }

  // ---- Building commands ------------------------------------------------------

  ParsedCommand _build(Intent intent, String s, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    switch (intent) {
      case Intent.alarmCreate:
        final m = TimeParser.extract(s, bareForIsTime: true);
        final t = TimeParser.resolve(m, now, bias: TimeBias.alarm);
        if (t == null || !t.hasTime || (!m.hasTime && m.part != null)) {
          return ParsedCommand(
            intent: intent,
            source: s,
            question: m.part != null
                ? 'What time in the ${m.part!.name} should the alarm ring?'
                : 'What time should the alarm ring?',
          );
        }
        return ParsedCommand(
          intent: intent,
          source: s,
          command: CreateAlarm(
            at: t.at,
            repeat: t.repeat,
            label: _alarmLabel(m.rest),
          ),
          assumptions: t.assumptions,
        );

      case Intent.alarmCancel:
        if (_has(s, r'\ball\b')) {
          return ParsedCommand(
            intent: intent,
            source: s,
            command: const CancelAlarm(all: true),
          );
        }
        final m = TimeParser.extract(s, bareForIsTime: true);
        if (m.hour == null) {
          return ParsedCommand(
            intent: intent,
            source: s,
            question: 'Which alarm should I cancel?',
          );
        }
        final t = TimeParser.resolve(m, now, bias: TimeBias.alarm)!;
        return ParsedCommand(
          intent: intent,
          source: s,
          command: CancelAlarm(hour: t.at.hour, minute: t.at.minute),
          assumptions: t.assumptions,
        );

      case Intent.reminderCreate:
        final m = TimeParser.extract(s, bareForIsTime: true);
        final title = _title(
          m.rest,
          r'(?:remind me|set (?:a )?reminder|add (?:a )?reminder|create (?:a )?reminder|reminder|do not let me forget)(?: to| about| for| that| of)?',
        );
        if (title.isEmpty) {
          return ParsedCommand(
            intent: intent,
            source: s,
            question: 'What should I remind you about?',
          );
        }
        final t = TimeParser.resolve(m, now);
        if (t == null) {
          return ParsedCommand(
            intent: intent,
            source: s,
            question: 'When should I remind you to ${title.toLowerCase()}?',
          );
        }
        var at = t.at;
        final assumptions = [...t.assumptions];
        if (!t.hasTime) {
          at = DateTime(at.year, at.month, at.day, 9);
          assumptions.add('No time given: 9:00 AM');
          if (!at.isAfter(now)) {
            return ParsedCommand(
              intent: intent,
              source: s,
              question:
                  'What time should I remind you to ${title.toLowerCase()}?',
            );
          }
        }
        return ParsedCommand(
          intent: intent,
          source: s,
          command: CreateReminder(title: title, at: at, repeat: t.repeat),
          assumptions: assumptions,
        );

      case Intent.taskCreate:
        final m = TimeParser.extract(s);
        final title = _title(
          m.rest,
          r'(?:i need to|i have to|need to|have to|i must|i should|add (?:a )?task(?: to)?|todo|to do)',
        );
        if (title.isEmpty) {
          return ParsedCommand(
            intent: intent,
            source: s,
            question: 'What is the task?',
          );
        }
        final t = TimeParser.resolve(m, now);
        return ParsedCommand(
          intent: intent,
          source: s,
          command: CreateTask(
            title: title,
            due: t?.at,
            dueHasTime: t?.hasTime ?? false,
          ),
          assumptions: t?.assumptions ?? const [],
        );

      case Intent.taskComplete:
        final query =
            _title(
              s,
              r'(?:i )?(?:completed|finished|am done with|done with|mark)(?: the| my)?',
            ).replaceAll(
              RegExp(
                r'\s+(?:as )?(?:done|complete|completed)$',
                caseSensitive: false,
              ),
              '',
            );
        if (query.isEmpty) {
          return ParsedCommand(
            intent: intent,
            source: s,
            question: 'Which task did you finish?',
          );
        }
        return ParsedCommand(
          intent: intent,
          source: s,
          command: CompleteTask(query: query),
        );

      case Intent.eventCreate:
        final m = TimeParser.extract(s);
        final title = _title(
          m.rest,
          r'(?:i have|there is|add|schedule|book|create)(?: an?| my)?',
        );
        final t = TimeParser.resolve(m, now);
        if (t == null || !t.hasTime) {
          return ParsedCommand(
            intent: intent,
            source: s,
            question:
                'What time is the ${title.isEmpty ? 'event' : title.toLowerCase()}?',
          );
        }
        return ParsedCommand(
          intent: intent,
          source: s,
          command: CreateEvent(
            title: title.isEmpty ? 'Event' : title,
            start: t.at,
          ),
          assumptions: t.assumptions,
        );

      case Intent.expenseAdd:
      case Intent.incomeAdd:
        return _transaction(intent, s, now, today);

      case Intent.querySpending:
        return ParsedCommand(
          intent: intent,
          source: s,
          command: QuerySpending(
            range: _range(s, today, fallback: 'this month'),
            category: Vocabulary.match(Vocabulary.expenseCategories, s),
          ),
        );

      case Intent.queryPlan:
        return ParsedCommand(
          intent: intent,
          source: s,
          command: QueryPlan(range: _range(s, today, fallback: 'today')),
        );

      case Intent.queryTasks:
        return ParsedCommand(
          intent: intent,
          source: s,
          command: const QueryPendingTasks(),
        );

      case Intent.habitDone:
        final date = _has(s, r'\byesterday\b')
            ? today.subtract(const Duration(days: 1))
            : today;
        return ParsedCommand(
          intent: intent,
          source: s,
          command: MarkHabitDone(
            habit: Vocabulary.match(Vocabulary.habits, s)!,
            date: date,
          ),
        );

      case Intent.unknown:
        return ParsedCommand(
          intent: intent,
          source: s,
          question: notUnderstood,
        );
    }
  }

  ParsedCommand _transaction(
    Intent intent,
    String s,
    DateTime now,
    DateTime today,
  ) {
    final isExpense = intent == Intent.expenseAdd;
    final m = TimeParser.extract(s);

    // Prefer an amount next to "rupees"; else the first plain number.
    final rest = m.rest;
    final money =
        RegExp(r'\b(\d+(?:\.\d+)?) rupees\b').firstMatch(rest) ??
        RegExp(_amount).firstMatch(rest);
    if (money == null) {
      return ParsedCommand(
        intent: intent,
        source: s,
        question: isExpense
            ? 'How much did you spend?'
            : 'How much did you receive?',
      );
    }
    final value = double.parse(money.groupCount >= 1 ? money[1]! : money[0]!);
    if (value <= 0) {
      return ParsedCommand(
        intent: intent,
        source: s,
        question: 'How much was it?',
      );
    }

    final assumptions = <String>[];
    var date = today;
    final t = TimeParser.resolve(m, now);
    if (t != null) {
      date = DateTime(t.at.year, t.at.month, t.at.day);
      if (date.isAfter(today)) {
        // Money already spent cannot be in the future ("on the 5th").
        date = DateTime(date.year, date.month - 1, date.day);
        if (date.isAfter(today) || m.dayOffset != null) date = today;
        assumptions.add('Date taken as the most recent one');
      }
    }

    final category = isExpense
        ? Vocabulary.match(Vocabulary.expenseCategories, s) ?? 'Other'
        : Vocabulary.match(Vocabulary.incomeCategories, s) ?? 'Other';
    if (category == 'Other') assumptions.add('Category: Other');

    return ParsedCommand(
      intent: intent,
      source: s,
      command: AddTransaction(
        type: isExpense ? TransactionType.expense : TransactionType.income,
        amountPaise: (value * 100).round(),
        category: category,
        description: _distinct(_description(rest, money), category),
        date: date,
        paymentMethod: Vocabulary.match(Vocabulary.paymentMethods, s),
      ),
      assumptions: assumptions,
    );
  }

  // ---- Slot helpers ------------------------------------------------------------

  static String _title(String rest, String leadPattern) {
    var t = rest.replaceFirst(
      RegExp('^(?:i want to |i would like to )?$leadPattern\\b'),
      '',
    );
    t = t.replaceAll(RegExp(r'^\s*(?:to|about|for|that|me|my)\s+'), '');
    t = t.replaceAll(RegExp(r'\s+(?:on|at|by|for|in|the|from|to)$'), '');
    t = t.trim();
    if (t.isEmpty) return t;
    return t[0].toUpperCase() + t.substring(1);
  }

  static String? _alarmLabel(String rest) {
    final t = rest
        .replaceAll(
          RegExp(
            r'\b(?:set|create|add|put|make|an?|alarm|wake me up|wake me|wake up|me|up)\b',
          ),
          ' ',
        )
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
        .replaceAll(RegExp(r'^(?:for|to|called|named|labelled|labeled)\s*'), '')
        .replaceAll(RegExp(r'\s*(?:for|at|on|to)$'), '')
        .trim();
    if (t.isEmpty) return null;
    return t[0].toUpperCase() + t.substring(1);
  }

  static String? _description(String rest, RegExpMatch money) {
    final after = rest.substring(money.end);
    final m = RegExp(
      r'\b(?:on|for|at) (?:my |the |a |some )?([a-z ]+?)(?:\s+(?:via|using|by|with|through|from|in)\b.*)?$',
    ).firstMatch(after);
    var d = m?[1]?.trim();
    d = d?.replaceAll(RegExp(r'\b(?:rupees)\b'), '').trim();
    if (d == null || d.isEmpty) return null;
    return d[0].toUpperCase() + d.substring(1);
  }

  /// No description when it only repeats the category ("Travel · Travel").
  static String? _distinct(String? description, String category) =>
      description?.toLowerCase() == category.toLowerCase() ? null : description;

  static DateRange _range(
    String s,
    DateTime today, {
    required String fallback,
  }) {
    DateRange day(DateTime d, String label) =>
        DateRange(d, d.add(const Duration(days: 1)), label);
    final monday = today.subtract(Duration(days: today.weekday - 1));
    final label =
        RegExp(
          r'\b(?:today|tomorrow|yesterday|this week|next week|last week|this month|last month)\b',
        ).firstMatch(s)?[0] ??
        fallback;
    return switch (label) {
      'today' => day(today, label),
      'tomorrow' => day(today.add(const Duration(days: 1)), label),
      'yesterday' => day(today.subtract(const Duration(days: 1)), label),
      'this week' => DateRange(
        monday,
        monday.add(const Duration(days: 7)),
        label,
      ),
      'next week' => DateRange(
        monday.add(const Duration(days: 7)),
        monday.add(const Duration(days: 14)),
        label,
      ),
      'last week' => DateRange(
        monday.subtract(const Duration(days: 7)),
        monday,
        label,
      ),
      'last month' => DateRange(
        DateTime(today.year, today.month - 1),
        DateTime(today.year, today.month),
        label,
      ),
      _ => DateRange(
        DateTime(today.year, today.month),
        DateTime(today.year, today.month + 1),
        'this month',
      ),
    };
  }
}

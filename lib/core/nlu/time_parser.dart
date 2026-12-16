import 'command.dart';

enum DayPart { morning, afternoon, evening, night }

/// How to read an hour without AM/PM.
enum TimeBias {
  /// Alarms: 1–6 means early morning.
  alarm,

  /// Reminders, events: 1–6 means afternoon/evening.
  daytime,
}

/// The time words found in a request, before they become a date.
class TimeMention {
  int? dayOffset; // today 0, tomorrow 1, day after 2, yesterday -1
  int? weekday;
  bool nextWeek = false;
  int? day;
  int? month;
  int? hour;
  int minute = 0;
  bool? pm;
  DayPart? part;
  Duration? relative;
  Recurrence? recurrence;
  bool monthlyNoDay = false;
  bool weeklyNoDay = false;

  /// The request with all time words removed (for titles and amounts).
  String rest = '';

  bool get hasTime => hour != null || relative != null;
  bool get hasDate => dayOffset != null || weekday != null || day != null;
  bool get isEmpty =>
      !hasTime && !hasDate && part == null && recurrence == null;
}

/// A mention turned into a moment, with every choice made on the way.
class ResolvedTime {
  const ResolvedTime(
    this.at, {
    required this.hasTime,
    this.repeat,
    this.assumptions = const [],
  });

  /// Local time. When [hasTime] is false, only the date part counts.
  final DateTime at;
  final bool hasTime;
  final Recurrence? repeat;
  final List<String> assumptions;
}

abstract final class TimeParser {
  static const _weekdays = {
    'monday': 1,
    'tuesday': 2,
    'wednesday': 3,
    'thursday': 4,
    'friday': 5,
    'saturday': 6,
    'sunday': 7,
  };
  static const _months = {
    'january': 1,
    'jan': 1,
    'february': 2,
    'feb': 2,
    'march': 3,
    'mar': 3,
    'april': 4,
    'apr': 4,
    'may': 5,
    'june': 6,
    'jun': 6,
    'july': 7,
    'jul': 7,
    'august': 8,
    'aug': 8,
    'september': 9,
    'sep': 9,
    'sept': 9,
    'october': 10,
    'oct': 10,
    'november': 11,
    'nov': 11,
    'december': 12,
    'dec': 12,
  };
  static const _parts = {
    'morning': DayPart.morning,
    'afternoon': DayPart.afternoon,
    'evening': DayPart.evening,
    'night': DayPart.night,
  };

  static final _wd = _weekdays.keys.join('|');
  static final _mo = _months.keys.join('|');
  static const _pt = 'morning|afternoon|evening|night';
  static const _ord = r'(?:st|nd|rd|th)';
  static const _notQuantity =
      r'(?! ?(?:rupees|minutes?|mins?|hours?|hrs?|days?|people|times|kg|km|litres?))';

  /// Finds time words in normalised text.
  ///
  /// [bareForIsTime]: in alarm/reminder requests, "for 6" is a time.
  static TimeMention extract(String text, {bool bareForIsTime = false}) {
    final m = TimeMention();
    var t = ' $text ';

    bool take(String pattern, bool Function(RegExpMatch) on) {
      for (final match in RegExp(pattern).allMatches(t)) {
        if (on(match)) {
          t = t
              .replaceRange(match.start, match.end, ' ')
              .replaceAll(RegExp(' {2,}'), ' ');
          return true;
        }
      }
      return false;
    }

    bool setTime(String? h, String? min, String? ampm) {
      final hour = int.parse(h!);
      final minute = min == null ? 0 : int.parse(min);
      if (hour > 23 || minute > 59) return false;
      if (ampm != null && (hour == 0 || hour > 12)) return false;
      m
        ..hour = hour
        ..minute = minute
        ..pm = ampm == null ? null : ampm == 'pm';
      return true;
    }

    // Relative: "in 20 minutes", "after 2 hours"
    take(r'\b(?:in|after) (\d+) (minutes?|mins?|hours?|hrs?|days?)\b', (x) {
      final n = int.parse(x[1]!);
      final unit = x[2]!;
      m.relative = unit.startsWith('d')
          ? Duration(days: n)
          : unit.startsWith('h')
          ? Duration(hours: n)
          : Duration(minutes: n);
      return true;
    });

    // Recurrence.
    take(
      '\\b(?:every month on (?:the )?(\\d{1,2})$_ord?|on (?:the )?(\\d{1,2})$_ord? of every month|(?:on )?(?:the )?(\\d{1,2})$_ord every month)\\b',
      (x) {
        final d = int.parse((x[1] ?? x[2] ?? x[3])!);
        if (d < 1 || d > 31) return false;
        m.recurrence = Recurrence.monthly(d);
        return true;
      },
    );
    if (m.recurrence == null) {
      take(r'\b(?:every month|monthly)\b', (_) => m.monthlyNoDay = true);
    }
    take('\\bevery ($_wd)s?\\b', (x) {
      m.recurrence = Recurrence.weekly(_weekdays[x[1]]!);
      return true;
    });
    if (m.recurrence == null) {
      take(r'\b(?:every week|weekly)\b', (_) => m.weeklyNoDay = true);
    }
    take('\\bevery ($_pt)\\b', (x) {
      m.recurrence = const Recurrence.daily();
      m.part = _parts[x[1]];
      return true;
    });
    take(r'\b(?:every day|daily)\b', (_) {
      m.recurrence = const Recurrence.daily();
      return true;
    });

    // Relative days.
    take(r'\bday after tomorrow\b', (_) {
      m.dayOffset = 2;
      return true;
    });
    take(r'\btomorrow\b', (_) {
      m.dayOffset = 1;
      return true;
    });
    take(r'\btonight\b', (_) {
      m
        ..dayOffset = 0
        ..part = DayPart.night;
      return true;
    });
    take(r'\btoday\b', (_) {
      m.dayOffset = 0;
      return true;
    });
    take(r'\byesterday\b', (_) {
      m.dayOffset = -1;
      return true;
    });

    // Weekdays: "friday", "on friday", "next friday", "this friday"
    take('\\b(?:(next|this|on|coming) )?($_wd)\\b', (x) {
      m
        ..weekday = _weekdays[x[2]]
        ..nextWeek = x[1] == 'next';
      return true;
    });

    // Calendar dates: "5th december", "the 5 of dec", "december 5th"
    take('\\b(?:on )?(?:the )?(\\d{1,2})$_ord?(?: of)? ($_mo)\\b', (x) {
      final d = int.parse(x[1]!);
      if (d < 1 || d > 31) return false;
      m
        ..day = d
        ..month = _months[x[2]];
      return true;
    });
    if (m.day == null) {
      take('\\b(?:on )?($_mo) (\\d{1,2})$_ord?\\b', (x) {
        final d = int.parse(x[2]!);
        if (d < 1 || d > 31) return false;
        m
          ..day = d
          ..month = _months[x[1]];
        return true;
      });
    }
    // Day of month needs an ordinal so it is not read as an amount.
    if (m.day == null) {
      take('\\b(?:on )?(?:the )?(\\d{1,2})$_ord\\b', (x) {
        final d = int.parse(x[1]!);
        if (d < 1 || d > 31) return false;
        m.day = d;
        return true;
      });
    }

    // Times.
    final timeLead = r'(?:at |for |by |around |till |until )?';
    // "morning 7", "evening at 6:30" (Hinglish order: "subah 7 baje")
    take(
          '\\b($_pt) (?:at |around )?(\\d{1,2})(?::(\\d{2}))?(?: (am|pm))?\\b$_notQuantity',
          (x) {
            if (!setTime(x[2], x[3], x[4])) return false;
            m.part = _parts[x[1]];
            return true;
          },
        ) ||
        take(
          '\\b$timeLead(\\d{1,2})(?::(\\d{2}))?(?: (am|pm))? (?:in the |at |this )?($_pt)\\b',
          (x) {
            if (!setTime(x[1], x[2], x[3])) return false;
            m.part = _parts[x[4]];
            return true;
          },
        ) ||
        take(
          '\\b$timeLead(\\d{1,2}):(\\d{2})(?: (am|pm))?\\b',
          (x) => setTime(x[1], x[2], x[3]),
        ) ||
        take(
          '\\b$timeLead(\\d{1,2}) (am|pm)\\b',
          (x) => setTime(x[1], null, x[2]),
        ) ||
        take(
          '\\b(?:at|around|by|till|until) (\\d{1,2})\\b$_notQuantity',
          (x) => setTime(x[1], null, null),
        ) ||
        (bareForIsTime &&
            take(
              '\\bfor (\\d{1,2})\\b$_notQuantity',
              (x) => setTime(x[1], null, null),
            ));

    // A part of day on its own: "tomorrow morning", "in the evening"
    if (m.part == null) {
      take('\\b(?:in the |this |at )?($_pt)\\b', (x) {
        m.part = _parts[x[1]];
        return true;
      });
    }

    m.rest = t.replaceAll(RegExp(r'\s+'), ' ').trim();
    return m;
  }

  /// Turns a mention into a local date-time, relative to [now].
  /// Returns null when the mention has no date and no time.
  static ResolvedTime? resolve(
    TimeMention m,
    DateTime now, {
    TimeBias bias = TimeBias.daytime,
  }) {
    final assumptions = <String>[];
    final today = DateTime(now.year, now.month, now.day);

    if (m.relative != null) {
      return ResolvedTime(
        now.add(m.relative!),
        hasTime: true,
        repeat: m.recurrence,
      );
    }

    // Hour on the 24-hour clock.
    int? hour24;
    if (m.hour != null) {
      hour24 = _to24(m, bias, assumptions);
    } else if (m.part != null) {
      hour24 = switch (m.part!) {
        DayPart.morning => 8,
        DayPart.afternoon => 14,
        DayPart.evening => 18,
        DayPart.night => 21,
      };
      assumptions.add('${_partName(m.part!)} taken as ${_clock(hour24, 0)}');
    }
    final minute = m.hour != null ? m.minute : 0;

    // After midnight, "tomorrow morning" means the coming morning.
    var dayOffset = m.dayOffset;
    if (dayOffset == 1 && now.hour < 4 && hour24 != null && hour24 < 12) {
      dayOffset = 0;
      assumptions.add(
        'It is after midnight, so "tomorrow morning" means today',
      );
    }

    bool isFuture(DateTime d) => hour24 == null
        ? !d.isBefore(today)
        : DateTime(d.year, d.month, d.day, hour24, minute).isAfter(now);

    DateTime? date;
    var repeat = m.recurrence;
    if (dayOffset != null) {
      date = today.add(Duration(days: dayOffset));
    } else if (m.weekday != null) {
      date = _weekdayDate(
        today,
        m.weekday!,
        nextWeek: m.nextWeek,
        isFuture: isFuture,
      );
    } else if (m.day != null && m.month != null) {
      date = DateTime(
        today.year,
        m.month!,
        _clampDay(today.year, m.month!, m.day!, assumptions),
      );
      if (!isFuture(date)) {
        date = DateTime(
          today.year + 1,
          m.month!,
          _clampDay(today.year + 1, m.month!, m.day!, assumptions),
        );
      }
    } else if (m.day != null || repeat?.dayOfMonth != null) {
      date = _dayOfMonthDate(
        today,
        m.day ?? repeat!.dayOfMonth!,
        isFuture,
        assumptions,
      );
    } else if (repeat?.weekday != null) {
      date = _weekdayDate(
        today,
        repeat!.weekday!,
        nextWeek: false,
        isFuture: isFuture,
      );
    }

    if (date == null && hour24 == null) return null;

    if (date == null) {
      date = today;
      if (!isFuture(date)) date = today.add(const Duration(days: 1));
    }

    // Complete "every month" / "every week" from the chosen date.
    if (m.monthlyNoDay) repeat = Recurrence.monthly(date.day);
    if (m.weeklyNoDay) repeat = Recurrence.weekly(date.weekday);

    final at = DateTime(date.year, date.month, date.day, hour24 ?? 0, minute);
    return ResolvedTime(
      at,
      hasTime: hour24 != null,
      repeat: repeat,
      assumptions: assumptions,
    );
  }

  static int _to24(TimeMention m, TimeBias bias, List<String> assumptions) {
    final h = m.hour!;
    if (m.pm != null) return m.pm! ? (h % 12) + 12 : h % 12;
    if (h == 0 || h > 12) return h; // already 24-hour
    if (m.part != null) {
      return switch (m.part!) {
        DayPart.morning => h % 12,
        DayPart.afternoon || DayPart.evening => (h % 12) + 12,
        DayPart.night => h >= 5 ? (h % 12) + 12 : h % 12,
      };
    }
    // No AM/PM and no part of day: pick the likely one, and say so.
    final pm = switch (h) {
      12 => true,
      >= 7 && <= 11 => false,
      _ => bias == TimeBias.daytime, // 1–6
    };
    final h24 = pm ? (h % 12) + 12 : h % 12;
    assumptions.add('${_clock(h24, m.minute)} (${pm ? 'PM' : 'AM'} assumed)');
    return h24;
  }

  static DateTime _weekdayDate(
    DateTime today,
    int weekday, {
    required bool nextWeek,
    required bool Function(DateTime) isFuture,
  }) {
    if (nextWeek) {
      // "next friday" = the Friday of next week (Monday–Sunday).
      final nextMonday = today.add(Duration(days: 8 - today.weekday));
      return nextMonday.add(Duration(days: weekday - 1));
    }
    final diff = (weekday - today.weekday) % 7;
    final date = today.add(Duration(days: diff));
    return isFuture(date) ? date : date.add(const Duration(days: 7));
  }

  static DateTime _dayOfMonthDate(
    DateTime today,
    int day,
    bool Function(DateTime) isFuture,
    List<String> assumptions,
  ) {
    var y = today.year, mo = today.month;
    var date = DateTime(y, mo, _clampDay(y, mo, day, assumptions));
    if (!isFuture(date)) {
      mo++;
      if (mo > 12) {
        mo = 1;
        y++;
      }
      date = DateTime(y, mo, _clampDay(y, mo, day, assumptions));
    }
    return date;
  }

  static int _clampDay(int year, int month, int day, List<String> assumptions) {
    final last = DateTime(year, month + 1, 0).day;
    if (day <= last) return day;
    const note = 'Day moved to the last day of the month';
    if (!assumptions.contains(note)) assumptions.add(note);
    return last;
  }

  static String _partName(DayPart p) => switch (p) {
    DayPart.morning => 'Morning',
    DayPart.afternoon => 'Afternoon',
    DayPart.evening => 'Evening',
    DayPart.night => 'Night',
  };

  static String _clock(int h24, int minute) {
    final h12 = h24 % 12 == 0 ? 12 : h24 % 12;
    return '$h12:${minute.toString().padLeft(2, '0')} ${h24 < 12 ? 'AM' : 'PM'}';
  }
}

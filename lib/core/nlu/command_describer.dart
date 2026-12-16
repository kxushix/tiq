import 'command.dart';

/// One short line that says what tiQ understood, e.g.
/// "Alarm · Tomorrow 6:00 AM" or "Expense · ₹250 · Food · Lunch".
///
/// Shown to the user before anything is saved, so every choice is visible.
abstract final class CommandDescriber {
  static const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  static const _weekdayNames = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  static String describe(Command c, DateTime now) => switch (c) {
    CreateAlarm() => _join([
      'Alarm',
      when(c.at, now),
      _repeat(c.repeat),
      c.label,
    ]),
    CancelAlarm() =>
      c.all
          ? 'Cancel all alarms'
          : 'Cancel alarm · ${clock(c.hour!, c.minute)}',
    CreateReminder() => _join([
      'Reminder',
      c.title,
      when(c.at, now),
      _repeat(c.repeat),
    ]),
    CreateTask() => _join([
      'Task',
      c.title,
      if (c.due != null) 'due ${when(c.due!, now, withTime: c.dueHasTime)}',
    ]),
    CompleteTask() => 'Complete task · ${c.query}',
    CreateEvent() => _join(['Event', c.title, when(c.start, now)]),
    AddTransaction() => _join([
      c.type == TransactionType.expense ? 'Expense' : 'Income',
      rupees(c.amountPaise),
      c.category,
      c.description,
      c.paymentMethod,
      if (!_sameDay(c.date, now)) when(c.date, now, withTime: false),
    ]),
    QuerySpending() => _join(['Spending', c.category, _capital(c.range.label)]),
    QueryPlan() => 'Plan · ${_capital(c.range.label)}',
    QueryPendingTasks() => 'Pending tasks',
    MarkHabitDone() => _join([
      'Habit done',
      c.habit,
      _sameDay(c.date, now) ? 'Today' : when(c.date, now, withTime: false),
    ]),
  };

  /// "Today 6:00 PM", "Tomorrow 6:00 AM", "Fri 19 Dec, 9:00 AM".
  static String when(DateTime at, DateTime now, {bool withTime = true}) {
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(at.year, at.month, at.day);
    final diff = day.difference(today).inDays;
    final date = switch (diff) {
      0 => 'Today',
      1 => 'Tomorrow',
      -1 => 'Yesterday',
      _ =>
        '${_days[at.weekday - 1]} ${at.day} ${_months[at.month - 1]}'
            '${at.year != now.year ? ' ${at.year}' : ''}',
    };
    if (!withTime) return date;
    return '$date${diff.abs() <= 1 ? ' ' : ', '}${clock(at.hour, at.minute)}';
  }

  static String clock(int h24, int minute) {
    final h12 = h24 % 12 == 0 ? 12 : h24 % 12;
    return '$h12:${minute.toString().padLeft(2, '0')} ${h24 < 12 ? 'AM' : 'PM'}';
  }

  /// Indian grouping: 150000 paise → "₹1,500"; 15000000 → "₹1,50,000".
  static String rupees(int paise) {
    final whole = paise ~/ 100;
    final fraction = paise % 100;
    final digits = whole.toString();
    String grouped;
    if (digits.length <= 3) {
      grouped = digits;
    } else {
      final last3 = digits.substring(digits.length - 3);
      var head = digits.substring(0, digits.length - 3);
      final parts = <String>[];
      while (head.length > 2) {
        parts.insert(0, head.substring(head.length - 2));
        head = head.substring(0, head.length - 2);
      }
      if (head.isNotEmpty) parts.insert(0, head);
      grouped = '${parts.join(',')},$last3';
    }
    return '₹$grouped${fraction == 0 ? '' : '.${fraction.toString().padLeft(2, '0')}'}';
  }

  static String? _repeat(Recurrence? r) => switch (r?.frequency) {
    null => null,
    RecurrenceFrequency.daily => 'every day',
    RecurrenceFrequency.weekly => 'every ${_weekdayNames[r!.weekday! - 1]}',
    RecurrenceFrequency.monthly =>
      'every month on the ${_ordinal(r!.dayOfMonth!)}',
  };

  static String _ordinal(int n) {
    if (n >= 11 && n <= 13) return '${n}th';
    return switch (n % 10) {
      1 => '${n}st',
      2 => '${n}nd',
      3 => '${n}rd',
      _ => '${n}th',
    };
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static String _capital(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  static String _join(List<String?> parts) =>
      parts.whereType<String>().where((p) => p.isNotEmpty).join(' · ');
}

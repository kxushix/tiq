/// Typed commands: the contract between understanding (voice, text, a
/// model) and doing (alarms, reminders, finance …).
///
/// Every input path produces these, and every module consumes them, so a
/// failing model never blocks the app: the manual UI makes the same
/// commands.
library;

/// What the user asked for, known even when a question must come first.
enum Intent {
  alarmCreate,
  alarmCancel,
  reminderCreate,
  taskCreate,
  taskComplete,
  eventCreate,
  expenseAdd,
  incomeAdd,
  querySpending,
  queryPlan,
  queryTasks,
  habitDone,
  unknown,
}

enum TransactionType { expense, income }

enum RecurrenceFrequency { daily, weekly, monthly }

/// A repeat rule. Stored as an RFC 5545 RRULE; expanded by code, never
/// by a model.
class Recurrence {
  const Recurrence.daily()
    : frequency = RecurrenceFrequency.daily,
      weekday = null,
      dayOfMonth = null;

  /// [weekday] uses [DateTime.monday] … [DateTime.sunday].
  const Recurrence.weekly(int this.weekday)
    : frequency = RecurrenceFrequency.weekly,
      dayOfMonth = null;

  /// Days past the end of a short month fall on its last day.
  const Recurrence.monthly(int this.dayOfMonth)
    : frequency = RecurrenceFrequency.monthly,
      weekday = null;

  final RecurrenceFrequency frequency;
  final int? weekday;
  final int? dayOfMonth;

  static const _byDay = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];

  String toRRule() => switch (frequency) {
    RecurrenceFrequency.daily => 'FREQ=DAILY',
    RecurrenceFrequency.weekly => 'FREQ=WEEKLY;BYDAY=${_byDay[weekday! - 1]}',
    RecurrenceFrequency.monthly =>
      dayOfMonth! > 28
          // Months without this day: use the last day (e.g. 31 → 30 Apr).
          ? 'FREQ=MONTHLY;BYMONTHDAY=$dayOfMonth,-1;BYSETPOS=1'
          : 'FREQ=MONTHLY;BYMONTHDAY=$dayOfMonth',
  };

  @override
  bool operator ==(Object other) =>
      other is Recurrence &&
      other.frequency == frequency &&
      other.weekday == weekday &&
      other.dayOfMonth == dayOfMonth;

  @override
  int get hashCode => Object.hash(frequency, weekday, dayOfMonth);

  @override
  String toString() => toRRule();
}

/// A half-open local date range: [start] inclusive, [end] exclusive.
class DateRange {
  const DateRange(this.start, this.end, this.label);
  final DateTime start;
  final DateTime end;

  /// How the user said it: "today", "this month" …
  final String label;
}

sealed class Command {
  const Command();
}

final class CreateAlarm extends Command {
  const CreateAlarm({required this.at, this.repeat, this.label});
  final DateTime at;
  final Recurrence? repeat;
  final String? label;
}

/// Cancels alarms at a time of day, or all alarms.
final class CancelAlarm extends Command {
  const CancelAlarm({this.hour, this.minute = 0, this.all = false});
  final int? hour;
  final int minute;
  final bool all;
}

final class CreateReminder extends Command {
  const CreateReminder({required this.title, required this.at, this.repeat});
  final String title;
  final DateTime at;
  final Recurrence? repeat;
}

final class CreateTask extends Command {
  const CreateTask({required this.title, this.due, this.dueHasTime = false});
  final String title;
  final DateTime? due;

  /// False when only a day was given ("on Friday").
  final bool dueHasTime;
}

final class CompleteTask extends Command {
  const CompleteTask({required this.query});

  /// Words to match against pending tasks.
  final String query;
}

final class CreateEvent extends Command {
  const CreateEvent({required this.title, required this.start});
  final String title;
  final DateTime start;
}

final class AddTransaction extends Command {
  const AddTransaction({
    required this.type,
    required this.amountPaise,
    required this.category,
    required this.date,
    this.description,
    this.paymentMethod,
    this.currency = 'INR',
  });
  final TransactionType type;

  /// Integer minor units (paise). Never a double.
  final int amountPaise;
  final String currency;
  final String category;
  final String? description;
  final DateTime date;
  final String? paymentMethod;
}

final class QuerySpending extends Command {
  const QuerySpending({required this.range, this.category});
  final DateRange range;
  final String? category;
}

final class QueryPlan extends Command {
  const QueryPlan({required this.range});
  final DateRange range;
}

final class QueryPendingTasks extends Command {
  const QueryPendingTasks();
}

final class MarkHabitDone extends Command {
  const MarkHabitDone({required this.habit, required this.date});
  final String habit;
  final DateTime date;
}

/// The result for one request inside what the user said.
class ParsedCommand {
  const ParsedCommand({
    required this.intent,
    required this.source,
    this.command,
    this.question,
    this.assumptions = const [],
  });

  /// What the user asked for. Set also when [question] is asked first.
  final Intent intent;

  /// The part of the user's text this came from.
  final String source;

  /// Null when [question] must be answered first.
  final Command? command;

  /// A clarification to ask instead of guessing.
  final String? question;

  /// Choices made for the user ("6:00 taken as AM"); always shown.
  final List<String> assumptions;

  bool get needsClarification => question != null;
}

/// The tiQ database schema.
///
/// Three layers, so tiQ can always explain itself:
///
/// ```
/// captures            what the user said
///  └─ interpretations what tiQ understood (intent, typed payload, question)
///      ├─ assumptions what tiQ chose for the user
///      └─ items       what tiQ did: reminders, alarms, tasks, events,
///                     transactions, habit logs
/// ```
///
/// Strict by design: every rule that can live in SQLite does (NOT NULL,
/// CHECK, UNIQUE, foreign keys, allowed enum values), so bad data cannot
/// be written even by a bug in Dart.
///
/// Conventions:
/// - Instants (`*_at`) are `DateTime`s, stored by Drift as Unix seconds.
/// - Calendar days without a time are `yyyy-MM-dd` text (see [LocalDay]).
/// - Money is integer paise. Never a double.
/// - Repeats are RFC 5545 RRULE text, made only by `Recurrence.toRRule`.
/// - Deletes are hard deletes. Items keep a nullable link to the
///   interpretation that made them; it is null for items made by hand.
// Drift columns use their own getter inside check(); this is how Drift
// works, not recursion.
// ignore_for_file: recursive_getters
library;

import 'package:drift/drift.dart';

import '../nlu/command.dart';

/// How a capture was entered.
enum CaptureInput { voice, typed }

/// What happened to one interpretation when the capture was saved.
enum InterpretationStatus {
  /// The command was carried out: an item was made or changed.
  applied,

  /// tiQ asked a question instead of guessing. Nothing was changed.
  needsAnswer,

  /// The command points to something that does not exist (no pending task
  /// matches, no alarm at that time). Nothing was changed.
  noMatch,

  /// Understood, but nothing to store: a question about the data
  /// ("How much did I spend?") or a request tiQ cannot do yet.
  notApplied,
}

// ---- Shared column helpers ---------------------------------------------------

// Drift's generator reads these classes as written, so every rule is
// spelled out in place (no helpers). "Never blank" is SQL in
// customConstraints: SQLite trim() removes only spaces by default, so the
// rule names tab, line feed and carriage return too (char(9, 10, 13)).

// ---- Layer 1: what the user said ---------------------------------------------

@DataClassName('Capture')
class Captures extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// Exactly what the recogniser heard (or what was typed).
  TextColumn get rawText => text()();

  /// What the user saved, after any edits. The parser reads this.
  TextColumn get finalText => text()();

  TextColumn get input => textEnum<CaptureInput>().check(
    input.isIn(CaptureInput.values.map((e) => e.name)),
  )();

  /// For voice: true when recognition ran fully on the phone. Null when
  /// typed.
  BoolColumn get onDevice => boolean().nullable()();

  DateTimeColumn get createdAt => dateTime()();

  @override
  List<String> get customConstraints => [
    "CHECK (trim(raw_text, ' ' || char(9, 10, 13)) <> '')",
    "CHECK (trim(final_text, ' ' || char(9, 10, 13)) <> '')",
    // Typed text has no recogniser; voice always says which one ran.
    "CHECK ((input = 'typed') = (on_device IS NULL))",
  ];
}

// ---- Layer 2: what tiQ understood --------------------------------------------

@DataClassName('Interpretation')
class Interpretations extends Table {
  IntColumn get id => integer().autoIncrement()();

  IntColumn get captureId =>
      integer().references(Captures, #id, onDelete: KeyAction.cascade)();

  /// Order inside the capture: "I spent 250 and remind me…" → 0, 1.
  IntColumn get position => integer().check(position.isBiggerOrEqualValue(0))();

  /// The part of the capture this came from.
  TextColumn get sourceText => text()();

  TextColumn get intent =>
      textEnum<Intent>().check(intent.isIn(Intent.values.map((e) => e.name)))();

  TextColumn get status => textEnum<InterpretationStatus>().check(
    status.isIn(InterpretationStatus.values.map((e) => e.name)),
  )();

  /// The typed command as JSON, written only by `CommandCodec`. Null when
  /// tiQ asked a question instead.
  TextColumn get payload => text().nullable()();

  /// `CommandCodec.version` that wrote [payload].
  IntColumn get payloadVersion =>
      integer().nullable().check(payloadVersion.isBiggerOrEqualValue(1))();

  /// The question tiQ asked instead of guessing.
  TextColumn get question => text().nullable()();

  /// The exact line shown to the user when they saved, e.g.
  /// "Reminder · Call Rahul · Tomorrow 10:00 AM". Kept as history: the
  /// home screen redraws the line from [payload], so "Tomorrow" stays true.
  TextColumn get summary => text()();

  /// `CommandParser.version` that understood the text.
  IntColumn get parserVersion =>
      integer().check(parserVersion.isBiggerOrEqualValue(1))();

  DateTimeColumn get createdAt => dateTime()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {captureId, position},
  ];

  @override
  List<String> get customConstraints => [
    "CHECK (trim(source_text, ' ' || char(9, 10, 13)) <> '')",
    "CHECK (trim(summary, ' ' || char(9, 10, 13)) <> '')",
    "CHECK (question IS NULL OR trim(question, ' ' || char(9, 10, 13)) <> '')",
    // Exactly one of: a command (with its version) or a question.
    'CHECK ((payload IS NULL) = (payload_version IS NULL))',
    'CHECK ((payload IS NULL) <> (question IS NULL))',
    // A question means nothing was done yet, and the reverse.
    "CHECK ((question IS NOT NULL) = (status = 'needsAnswer'))",
  ];
}

@DataClassName('Assumption')
class Assumptions extends Table {
  IntColumn get id => integer().autoIncrement()();

  IntColumn get interpretationId =>
      integer().references(Interpretations, #id, onDelete: KeyAction.cascade)();

  IntColumn get position => integer().check(position.isBiggerOrEqualValue(0))();

  /// A choice tiQ made for the user, e.g. "6:00 taken as AM". Always shown.
  TextColumn get body => text()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {interpretationId, position},
  ];

  @override
  List<String> get customConstraints => [
    "CHECK (trim(body, ' ' || char(9, 10, 13)) <> '')",
  ];
}

// ---- Layer 3: what tiQ did ---------------------------------------------------

/// Columns every item has.
mixin ItemColumns on Table {
  IntColumn get id => integer().autoIncrement()();

  /// The interpretation that made this item. Null for items made by hand,
  /// and after the capture is deleted (the item stays).
  IntColumn get interpretationId => integer().nullable().references(
    Interpretations,
    #id,
    onDelete: KeyAction.setNull,
  )();

  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
}

@DataClassName('Reminder')
class Reminders extends Table with ItemColumns {
  TextColumn get title => text()();
  DateTimeColumn get dueAt => dateTime()();
  TextColumn get rrule => text().nullable()();

  @override
  List<String> get customConstraints => [
    "CHECK (trim(title, ' ' || char(9, 10, 13)) <> '')",
    "CHECK (rrule IS NULL OR rrule GLOB 'FREQ=*')",
  ];
}

@DataClassName('Alarm')
class Alarms extends Table with ItemColumns {
  /// The first time it rings. Repeats follow [rrule] from here.
  DateTimeColumn get ringAt => dateTime()();
  TextColumn get rrule => text().nullable()();
  TextColumn get label => text().nullable()();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();

  @override
  List<String> get customConstraints => [
    "CHECK (rrule IS NULL OR rrule GLOB 'FREQ=*')",
  ];
}

@DataClassName('TaskItem')
class Tasks extends Table with ItemColumns {
  TextColumn get title => text()();
  DateTimeColumn get dueAt => dateTime().nullable()();

  /// False when only a day was given ("on Friday").
  BoolColumn get dueHasTime => boolean().withDefault(const Constant(false))();

  /// Null while pending.
  DateTimeColumn get completedAt => dateTime().nullable()();

  @override
  List<String> get customConstraints => [
    "CHECK (trim(title, ' ' || char(9, 10, 13)) <> '')",
    'CHECK (due_has_time = 0 OR due_at IS NOT NULL)',
  ];
}

@DataClassName('CalendarEvent')
class Events extends Table with ItemColumns {
  TextColumn get title => text()();
  DateTimeColumn get startAt => dateTime()();

  @override
  List<String> get customConstraints => [
    "CHECK (trim(title, ' ' || char(9, 10, 13)) <> '')",
  ];
}

@DataClassName('MoneyTransaction')
class Transactions extends Table with ItemColumns {
  TextColumn get type => textEnum<TransactionType>().check(
    type.isIn(TransactionType.values.map((e) => e.name)),
  )();

  /// Integer paise. Always above zero; [type] says the direction.
  IntColumn get amountPaise =>
      integer().check(amountPaise.isBiggerThanValue(0))();

  /// ISO 4217, e.g. "INR".
  TextColumn get currency => text()
      .withDefault(const Constant('INR'))
      .check(currency.like('___') & currency.upper().equalsExp(currency))();

  TextColumn get category => text()();
  TextColumn get description => text().nullable()();
  TextColumn get paymentMethod => text().nullable()();

  /// The day it happened, `yyyy-MM-dd`.
  TextColumn get occurredOn => text()();

  @override
  List<String> get customConstraints => [
    "CHECK (trim(category, ' ' || char(9, 10, 13)) <> '')",
    // The shape, and a day that exists: SQLite moves 2026-02-30 to
    // March, so date() differs and the row is refused.
    "CHECK (occurred_on GLOB '[0-9][0-9][0-9][0-9]-[0-1][0-9]-[0-3][0-9]' AND date(occurred_on) IS occurred_on)",
  ];
}

@DataClassName('Habit')
class Habits extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// Unique, ignoring case: "Gym" and "gym" are one habit.
  TextColumn get name => text().unique().collate(Collate.noCase)();

  DateTimeColumn get createdAt => dateTime()();

  @override
  List<String> get customConstraints => [
    "CHECK (trim(name, ' ' || char(9, 10, 13)) <> '')",
  ];
}

@DataClassName('HabitLog')
class HabitLogs extends Table {
  IntColumn get id => integer().autoIncrement()();

  IntColumn get habitId =>
      integer().references(Habits, #id, onDelete: KeyAction.cascade)();

  /// The day it was done, `yyyy-MM-dd`.
  TextColumn get day => text()();

  IntColumn get interpretationId => integer().nullable().references(
    Interpretations,
    #id,
    onDelete: KeyAction.setNull,
  )();

  DateTimeColumn get createdAt => dateTime()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {habitId, day},
  ];

  @override
  List<String> get customConstraints => [
    // The shape, and a day that exists: SQLite moves 2026-02-30 to
    // March, so date() differs and the row is refused.
    "CHECK (day GLOB '[0-9][0-9][0-9][0-9]-[0-1][0-9]-[0-3][0-9]' AND date(day) IS day)",
  ];
}

/// A calendar day as `yyyy-MM-dd` text, from the local date.
abstract final class LocalDay {
  static String of(DateTime t) =>
      '${t.year.toString().padLeft(4, '0')}-'
      '${t.month.toString().padLeft(2, '0')}-'
      '${t.day.toString().padLeft(2, '0')}';
}

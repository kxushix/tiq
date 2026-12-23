import 'package:drift/drift.dart' show OrderingTerm;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiq/core/db/capture_repository.dart';
import 'package:tiq/core/db/tables.dart';
import 'package:tiq/core/db/tiq_database.dart';
import 'package:tiq/core/nlu/command.dart';
import 'package:tiq/core/nlu/command_parser.dart';

void main() {
  late TiqDatabase db;
  late CaptureRepository repo;
  final now = DateTime(2026, 12, 16, 22, 40); // Wednesday

  setUp(() {
    db = TiqDatabase(NativeDatabase.memory());
    repo = CaptureRepository(db, clock: () => now);
  });
  tearDown(() => db.close());

  /// Says [text] to tiQ and saves it, like the voice sheet does.
  Future<int> say(String text, {String? heard}) => repo.save(
    CaptureDraft(
      rawText: heard ?? text,
      finalText: text,
      input: CaptureInput.voice,
      onDevice: true,
    ),
    const CommandParser().parse(text, now: now),
  );

  test('one capture, two commands: expense and reminder', () async {
    await say(
      'I spent 250 on lunch and remind me to call Rahul tomorrow at 10',
      heard: 'i spent 250 on lunch and remind me to call rahul tomorrow at 10',
    );

    final capture = await db.select(db.captures).getSingle();
    expect(capture.rawText, startsWith('i spent'));
    expect(capture.finalText, startsWith('I spent'));
    expect(capture.onDevice, isTrue);

    final rows = await (db.select(
      db.interpretations,
    )..orderBy([(t) => OrderingTerm(expression: t.position)])).get();
    expect(rows.map((r) => r.intent), [
      Intent.expenseAdd,
      Intent.reminderCreate,
    ]);
    expect(
      rows.map((r) => r.status),
      everyElement(InterpretationStatus.applied),
    );
    expect(
      rows.map((r) => r.parserVersion),
      everyElement(CommandParser.version),
    );
    expect(rows.first.summary, 'Expense · ₹250 · Food · Lunch');

    final money = await db.select(db.transactions).getSingle();
    expect(money.amountPaise, 25000);
    expect(money.type, TransactionType.expense);
    expect(money.occurredOn, '2026-12-16');
    expect(money.interpretationId, rows[0].id);

    final reminder = await db.select(db.reminders).getSingle();
    expect(reminder.title, 'Call Rahul');
    expect(reminder.dueAt, DateTime(2026, 12, 17, 10));
    expect(reminder.interpretationId, rows[1].id);
  });

  test(
    'a question keeps its intent, stores no command and makes nothing',
    () async {
      await say('Remind me to call mom.');
      final row = await db.select(db.interpretations).getSingle();
      expect(row.intent, Intent.reminderCreate);
      expect(row.status, InterpretationStatus.needsAnswer);
      expect(row.payload, isNull);
      expect(row.question, 'When should I remind you to call mom?');
      expect(await db.select(db.reminders).get(), isEmpty);
    },
  );

  test('assumptions are stored in order', () async {
    await say('Remind me to call my friend tomorrow at 8.');
    final assumptions = await db.select(db.assumptions).get();
    expect(assumptions, isNotEmpty);
    expect(assumptions.map((a) => a.position), [
      for (var i = 0; i < assumptions.length; i++) i,
    ]);
  });

  test('alarm, then cancel it by time', () async {
    await say('Set an alarm for 6 am tomorrow.');
    expect(await db.select(db.alarms).get(), hasLength(1));
    await say('Cancel my 6 AM alarm.');
    expect(await db.select(db.alarms).get(), isEmpty);
    final last = await (db.select(
      db.interpretations,
    )..where((t) => t.intent.equalsValue(Intent.alarmCancel))).getSingle();
    expect(last.status, InterpretationStatus.applied);
  });

  test('cancelling an alarm that does not exist is noMatch', () async {
    await say('Cancel my 6 AM alarm.');
    final row = await db.select(db.interpretations).getSingle();
    expect(row.status, InterpretationStatus.noMatch);
  });

  test('complete a task only when exactly one matches', () async {
    await say('I need to finish the report on Friday.');
    await say('I finished the report.');
    final task = await db.select(db.tasks).getSingle();
    expect(task.completedAt, now);

    // Nothing pending matches any more.
    await say('I finished the report.');
    final rows = await db.select(db.interpretations).get();
    expect(rows.last.status, InterpretationStatus.noMatch);
  });

  test('two matching tasks: complete none', () async {
    await say('I need to write the report.');
    await say('I need to print the report.');
    await say('I finished the report.');
    final tasks = await db.select(db.tasks).get();
    expect(tasks.map((t) => t.completedAt), everyElement(isNull));
    final rows = await db.select(db.interpretations).get();
    expect(rows.last.status, InterpretationStatus.noMatch);
  });

  test('a question about the data stores the interpretation only', () async {
    await say('How much did I spend this month?');
    final row = await db.select(db.interpretations).getSingle();
    expect(row.intent, Intent.querySpending);
    expect(row.status, InterpretationStatus.notApplied);
    expect(row.payload, isNotNull);
  });

  test('bad input is refused before anything is written', () async {
    final parsed = const CommandParser().parse(
      'I spent 250 on lunch.',
      now: now,
    );
    await expectLater(
      repo.save(
        const CaptureDraft(
          rawText: 'x',
          finalText: '   ',
          input: CaptureInput.voice,
          onDevice: true,
        ),
        parsed,
      ),
      throwsArgumentError,
    );
    await expectLater(
      repo.save(
        const CaptureDraft(
          rawText: 'x',
          finalText: 'x',
          input: CaptureInput.typed,
          onDevice: true,
        ),
        parsed,
      ),
      throwsArgumentError,
    );
    expect(await db.select(db.captures).get(), isEmpty);
    expect(await db.select(db.transactions).get(), isEmpty);
  });

  test('a database error in the middle rolls back the whole capture', () async {
    final parsed = [
      ...const CommandParser().parse(
        'Remind me to call Rahul tomorrow at 10.',
        now: now,
      ),
      // Breaks the amount > 0 rule after the reminder is already written.
      ParsedCommand(
        intent: Intent.expenseAdd,
        source: 'spent nothing',
        command: AddTransaction(
          type: TransactionType.expense,
          amountPaise: 0,
          category: 'Food',
          date: now,
        ),
      ),
    ];
    await expectLater(
      repo.save(
        const CaptureDraft(
          rawText: 'x',
          finalText: 'x',
          input: CaptureInput.voice,
          onDevice: true,
        ),
        parsed,
      ),
      throwsA(isA<Exception>()),
    );
    expect(await db.select(db.captures).get(), isEmpty);
    expect(await db.select(db.interpretations).get(), isEmpty);
    expect(await db.select(db.reminders).get(), isEmpty);
  });

  test('watchQueue: newest first, with fresh lines and assumptions', () async {
    await say('I spent 250 on lunch.');
    await say('Remind me to call my friend tomorrow at 8.');
    final queue = await repo.watchQueue().first;
    expect(queue.map((e) => e.capture.finalText), [
      'Remind me to call my friend tomorrow at 8.',
      'I spent 250 on lunch.',
    ]);
    final reminder = queue.first.understood.single;
    expect(reminder.command, isA<CreateReminder>());
    expect(reminder.assumptions, isNotEmpty);
    // Two days later "Tomorrow" is no longer true: the line is redrawn.
    expect(reminder.describe(now), contains('Tomorrow'));
    expect(
      reminder.describe(now.add(const Duration(days: 2))),
      isNot(contains('Tomorrow')),
    );
  });

  test('an unreadable payload falls back to the saved summary', () async {
    await say('I spent 250 on lunch.');
    await db.customStatement(
      "UPDATE interpretations SET payload = '{\"kind\":\"x\"}'",
    );
    final line = (await repo.watchQueue().first).single.understood.single;
    expect(line.command, isNull);
    expect(line.describe(now), 'Expense · ₹250 · Food · Lunch');
  });

  test('habit done twice on one day is logged once', () async {
    await say('I went to the gym today.');
    await say('I went to the gym today.');
    expect(await db.select(db.habits).get(), hasLength(1));
    expect(await db.select(db.habitLogs).get(), hasLength(1));
  });
}

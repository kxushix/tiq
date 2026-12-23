import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiq/core/db/tables.dart';
import 'package:tiq/core/db/tiq_database.dart';
import 'package:tiq/core/nlu/command.dart';

/// The schema itself refuses bad data, even if Dart code has a bug.
void main() {
  late TiqDatabase db;
  final t = DateTime(2026, 12, 16, 22, 40);

  setUp(() => db = TiqDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<int> capture() => db
      .into(db.captures)
      .insert(
        CapturesCompanion.insert(
          rawText: 'hi',
          finalText: 'hi',
          input: CaptureInput.voice,
          onDevice: const Value(true),
          createdAt: t,
        ),
      );

  Future<int> interpretation(
    int captureId, {
    int position = 0,
    String? payload = '{}',
    int? payloadVersion = 1,
    String? question,
    InterpretationStatus status = InterpretationStatus.applied,
  }) => db
      .into(db.interpretations)
      .insert(
        InterpretationsCompanion.insert(
          captureId: captureId,
          position: position,
          sourceText: 'hi',
          intent: Intent.taskCreate,
          status: status,
          payload: Value(payload),
          payloadVersion: Value(payloadVersion),
          question: Value(question),
          summary: 'Task · Hi',
          parserVersion: 1,
          createdAt: t,
        ),
      );

  final refused = throwsA(isA<SqliteException>());

  test('foreign keys are on', () async {
    final rows = await db.customSelect('PRAGMA foreign_keys').get();
    expect(rows.single.read<int>('foreign_keys'), 1);
    expect(() => interpretation(999), refused);
  });

  group('captures', () {
    test('blank text is refused', () {
      expect(
        () => db
            .into(db.captures)
            .insert(
              CapturesCompanion.insert(
                rawText: 'hi',
                finalText: '   ',
                input: CaptureInput.voice,
                onDevice: const Value(true),
                createdAt: t,
              ),
            ),
        refused,
      );
    });

    test('voice needs onDevice, typed must not have it', () {
      CapturesCompanion row(CaptureInput input, bool? onDevice) =>
          CapturesCompanion.insert(
            rawText: 'hi',
            finalText: 'hi',
            input: input,
            onDevice: Value(onDevice),
            createdAt: t,
          );
      expect(
        () => db.into(db.captures).insert(row(CaptureInput.voice, null)),
        refused,
      );
      expect(
        () => db.into(db.captures).insert(row(CaptureInput.typed, true)),
        refused,
      );
    });

    test('unknown input value is refused', () {
      expect(
        () => db.customInsert(
          "INSERT INTO captures (raw_text, final_text, input, created_at) "
          "VALUES ('a', 'a', 'telepathy', 0)",
        ),
        refused,
      );
    });
  });

  group('interpretations', () {
    test('a command or a question, never both, never neither', () async {
      final c = await capture();
      expect(() => interpretation(c, question: 'When?'), refused);
      expect(
        () => interpretation(c, payload: null, payloadVersion: null),
        refused,
      );
      expect(() => interpretation(c, payloadVersion: null), refused);
    });

    test('a question must be needsAnswer, and only a question', () async {
      final c = await capture();
      expect(
        () => interpretation(
          c,
          payload: null,
          payloadVersion: null,
          question: 'When?',
        ),
        refused,
      );
      expect(
        () => interpretation(c, status: InterpretationStatus.needsAnswer),
        refused,
      );
      await interpretation(
        c,
        payload: null,
        payloadVersion: null,
        question: 'When?',
        status: InterpretationStatus.needsAnswer,
      );
    });

    test('unknown intent is refused', () async {
      final c = await capture();
      expect(
        () => db.customInsert(
          'INSERT INTO interpretations (capture_id, position, source_text, '
          "intent, status, payload, payload_version, summary, parser_version, created_at) "
          "VALUES ($c, 0, 'x', 'teleport', 'applied', '{}', 1, 'x', 1, 0)",
        ),
        refused,
      );
    });

    test('position is unique per capture', () async {
      final c = await capture();
      await interpretation(c);
      expect(() => interpretation(c), refused);
    });

    test('deleting a capture deletes its interpretations and assumptions, '
        'but keeps the items', () async {
      final c = await capture();
      final i = await interpretation(c);
      await db
          .into(db.assumptions)
          .insert(
            AssumptionsCompanion.insert(
              interpretationId: i,
              position: 0,
              body: '9 AM assumed',
            ),
          );
      await db
          .into(db.tasks)
          .insert(
            TasksCompanion.insert(
              interpretationId: Value(i),
              title: 'Hi',
              createdAt: t,
              updatedAt: t,
            ),
          );
      await (db.delete(db.captures)..where((r) => r.id.equals(c))).go();
      expect(await db.select(db.interpretations).get(), isEmpty);
      expect(await db.select(db.assumptions).get(), isEmpty);
      final task = await db.select(db.tasks).getSingle();
      expect(task.interpretationId, isNull);
    });
  });

  group('items', () {
    test(
      'money: amount above zero, 3-letter upper currency, real day',
      () async {
        TransactionsCompanion row({
          int amount = 25000,
          String currency = 'INR',
          String day = '2026-12-16',
        }) => TransactionsCompanion.insert(
          type: TransactionType.expense,
          amountPaise: amount,
          currency: Value(currency),
          category: 'Food',
          occurredOn: day,
          createdAt: t,
          updatedAt: t,
        );
        // Control: a valid row is accepted.
        await db.into(db.transactions).insert(row());
        expect(() => db.into(db.transactions).insert(row(amount: 0)), refused);
        expect(() => db.into(db.transactions).insert(row(amount: -5)), refused);
        expect(
          () => db.into(db.transactions).insert(row(currency: 'inr')),
          refused,
        );
        expect(
          () => db.into(db.transactions).insert(row(currency: 'RUPEE')),
          refused,
        );
        expect(
          () => db.into(db.transactions).insert(row(day: '16/12/2026')),
          refused,
        );
        expect(
          () => db.into(db.transactions).insert(row(day: 'today')),
          refused,
        );
      },
    );

    test('task with a time needs a due date', () async {
      await db
          .into(db.tasks)
          .insert(
            TasksCompanion.insert(
              title: 'Ok',
              dueAt: Value(t),
              dueHasTime: const Value(true),
              createdAt: t,
              updatedAt: t,
            ),
          );
      expect(
        () => db
            .into(db.tasks)
            .insert(
              TasksCompanion.insert(
                title: 'Hi',
                dueHasTime: const Value(true),
                createdAt: t,
                updatedAt: t,
              ),
            ),
        refused,
      );
    });

    test('repeat must be an RRULE', () async {
      await db
          .into(db.reminders)
          .insert(
            RemindersCompanion.insert(
              title: 'Rent',
              dueAt: t,
              rrule: const Value('FREQ=MONTHLY;BYMONTHDAY=5'),
              createdAt: t,
              updatedAt: t,
            ),
          );
      expect(
        () => db
            .into(db.reminders)
            .insert(
              RemindersCompanion.insert(
                title: 'Rent',
                dueAt: t,
                rrule: const Value('every month'),
                createdAt: t,
                updatedAt: t,
              ),
            ),
        refused,
      );
    });

    test('habit names are unique ignoring case; one log per day', () async {
      final id = await db
          .into(db.habits)
          .insert(HabitsCompanion.insert(name: 'Gym', createdAt: t));
      expect(
        () => db
            .into(db.habits)
            .insert(HabitsCompanion.insert(name: 'gym', createdAt: t)),
        refused,
      );
      HabitLogsCompanion log(String day) =>
          HabitLogsCompanion.insert(habitId: id, day: day, createdAt: t);
      await db.into(db.habitLogs).insert(log('2026-12-16'));
      expect(() => db.into(db.habitLogs).insert(log('2026-12-16')), refused);
      expect(() => db.into(db.habitLogs).insert(log('Dec 16')), refused);
    });
  });
}

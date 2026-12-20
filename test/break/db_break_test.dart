import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiq/core/db/capture_repository.dart';
import 'package:tiq/core/db/tables.dart';
import 'package:tiq/core/db/tiq_database.dart';
import 'package:tiq/core/nlu/command.dart';
import 'package:tiq/core/nlu/command_parser.dart';

/// Breaks found in the local DB change (feat/local-db).
void main() {
  late TiqDatabase db;
  late CaptureRepository repo;
  final now = DateTime(2026, 12, 16, 22, 40);

  setUp(() {
    db = TiqDatabase(NativeDatabase.memory());
    repo = CaptureRepository(db, clock: () => now);
  });
  tearDown(() => db.close());

  Future<int> say(String text) => repo.save(
    CaptureDraft(rawText: text, finalText: text, input: CaptureInput.typed),
    const CommandParser().parse(text, now: now),
  );

  Future<void> addTask(String title) => db
      .into(db.tasks)
      .insert(
        TasksCompanion.insert(title: title, createdAt: now, updatedAt: now),
      );

  Future<InterpretationStatus> lastStatus() async =>
      (await db.select(db.interpretations).get()).last.status;

  test('BREAK CompleteTask: "I finished the art" must not complete '
      '"Start the gym plan" (substring inside a word)', () async {
    await addTask('Start the gym plan');
    await say('I finished the art');

    final task = await db.select(db.tasks).getSingle();
    expect(task.completedAt, isNull, reason: 'wrong task marked done');
    expect(await lastStatus(), InterpretationStatus.noMatch);
  });

  test('BREAK CompleteTask: "%" in the query is a SQL LIKE wildcard and '
      'completes an unrelated task', () async {
    await addTask('Buy milk');
    await repo.save(
      const CaptureDraft(
        rawText: 'done',
        finalText: 'done',
        input: CaptureInput.typed,
      ),
      const [
        ParsedCommand(
          intent: Intent.taskComplete,
          source: 'done',
          command: CompleteTask(query: '%'),
        ),
      ],
    );
    final task = await db.select(db.tasks).getSingle();
    expect(task.completedAt, isNull);
  });

  test('BREAK CompleteTask: "_" in the query is a wildcard, so the one exact '
      'title "file_v2" is not found', () async {
    await addTask('Send file_v2');
    await addTask('Send fileXv2');
    await repo.save(
      const CaptureDraft(
        rawText: 'done',
        finalText: 'done',
        input: CaptureInput.typed,
      ),
      const [
        ParsedCommand(
          intent: Intent.taskComplete,
          source: 'done',
          command: CompleteTask(query: 'file_v2'),
        ),
      ],
    );
    final done = (await db.select(db.tasks).get())
        .where((t) => t.completedAt != null)
        .map((t) => t.title);
    expect(done, ['Send file_v2']);
  });

  test('BREAK save: emoji-only capture is stored with no interpretation and '
      'no question (silent, nothing shown)', () async {
    final id = await say('😀😀');
    final rows = await (db.select(
      db.interpretations,
    )..where((t) => t.captureId.equals(id))).get();
    expect(rows, isNotEmpty, reason: 'tiQ must ask, not store nothing');
  });

  group('BREAK schema is not as strict as tables.dart claims', () {
    test('a reminder title of only a newline is accepted '
        '(SQLite trim() strips spaces only)', () async {
      await expectLater(
        db
            .into(db.reminders)
            .insert(
              RemindersCompanion.insert(
                title: '\n\t',
                dueAt: now,
                createdAt: now,
                updatedAt: now,
              ),
            ),
        throwsA(isA<SqliteException>()),
      );
    });

    test('occurred_on "2026-02-30" (no such day) is accepted', () async {
      await expectLater(
        db
            .into(db.transactions)
            .insert(
              TransactionsCompanion.insert(
                type: TransactionType.expense,
                amountPaise: 100,
                category: 'Food',
                occurredOn: '2026-02-30',
                createdAt: now,
                updatedAt: now,
              ),
            ),
        throwsA(isA<SqliteException>()),
      );
    });
  });
}

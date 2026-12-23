import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tiq/core/db/command_codec.dart';
import 'package:tiq/core/nlu/command.dart';
import 'package:tiq/core/nlu/command_describer.dart';

void main() {
  final now = DateTime(2026, 12, 16, 22, 40);
  final at = DateTime(2026, 12, 17, 10, 0);
  final range = DateRange(DateTime(2026, 12), DateTime(2027), 'this month');

  /// One of every command, with every optional field set and unset.
  final commands = <Command>[
    CreateAlarm(at: at),
    CreateAlarm(
      at: at,
      repeat: const Recurrence.weekly(DateTime.monday),
      label: 'Gym',
    ),
    const CancelAlarm(hour: 6),
    const CancelAlarm(all: true),
    CreateReminder(title: 'Call Rahul', at: at),
    CreateReminder(
      title: 'Pay rent',
      at: at,
      repeat: const Recurrence.monthly(31),
    ),
    CreateReminder(title: 'Medicine', at: at, repeat: const Recurrence.daily()),
    const CreateTask(title: 'Buy milk'),
    CreateTask(title: 'Report', due: DateTime(2026, 12, 18), dueHasTime: false),
    CreateTask(title: 'Call', due: at, dueHasTime: true),
    const CompleteTask(query: 'report'),
    CreateEvent(title: 'Meeting', start: at),
    AddTransaction(
      type: TransactionType.expense,
      amountPaise: 25000,
      category: 'Food',
      date: DateTime(2026, 12, 16),
    ),
    AddTransaction(
      type: TransactionType.income,
      amountPaise: 5000000,
      currency: 'USD',
      category: 'Salary',
      description: 'December',
      date: DateTime(2026, 12, 1),
      paymentMethod: 'UPI',
    ),
    QuerySpending(range: range),
    QuerySpending(range: range, category: 'Food'),
    QueryPlan(range: range),
    const QueryPendingTasks(),
    MarkHabitDone(habit: 'Gym', date: DateTime(2026, 12, 16)),
  ];

  test('every command survives a round trip', () {
    for (final c in commands) {
      final back = CommandCodec.decode(CommandCodec.encode(c));
      expect(back.runtimeType, c.runtimeType);
      // Same JSON again, and the user sees the same line.
      expect(CommandCodec.toJson(back), CommandCodec.toJson(c));
      expect(
        CommandDescriber.describe(back, now),
        CommandDescriber.describe(c, now),
      );
    }
  });

  test('times come back as the same instant, in local time', () {
    final back = CommandCodec.decode(
      CommandCodec.encode(CreateEvent(title: 'x', start: at)),
    ) as CreateEvent;
    expect(back.start, at);
    expect(back.start.isUtc, isFalse);
    expect(
      CommandCodec.toJson(CreateEvent(title: 'x', start: at))['start'],
      endsWith('Z'),
    );
  });

  group('refuses bad payloads', () {
    Map<String, Object?> good() => CommandCodec.toJson(
      CreateReminder(title: 'Call', at: at, repeat: const Recurrence.daily()),
    );

    void refuses(Map<String, Object?> json) => expect(
      () => CommandCodec.decode(jsonEncode(json)),
      throwsFormatException,
    );

    test('not an object', () {
      expect(() => CommandCodec.decode('[1]'), throwsFormatException);
      expect(() => CommandCodec.decode('nope'), throwsFormatException);
    });
    test('unknown version', () {
      expect(
        () => CommandCodec.decode(jsonEncode(good()), payloadVersion: 2),
        throwsFormatException,
      );
    });
    test('unknown kind', () => refuses(good()..['kind'] = 'launchRocket'));
    test('missing field', () => refuses(good()..remove('title')));
    test('extra field', () => refuses(good()..['priority'] = 'high'));
    test('wrong type', () => refuses(good()..['title'] = 42));
    test('blank text', () => refuses(good()..['title'] = '  '));
    test(
      'local time without Z',
      () => refuses(good()..['at'] = '2026-12-17T10:00:00'),
    );
    test('made-up repeat', () => refuses(good()..['repeat'] = 'FREQ=HOURLY'));
    test(
      'non-canonical repeat',
      () => refuses(good()..['repeat'] = 'FREQ=MONTHLY;BYMONTHDAY=31'),
    );
    test('unknown money type', () {
      final j = CommandCodec.toJson(
        AddTransaction(
          type: TransactionType.expense,
          amountPaise: 1,
          category: 'x',
          date: at,
        ),
      )..['type'] = 'loan';
      refuses(j);
    });
    test('range that ends before it starts', () {
      final j = CommandCodec.toJson(QueryPlan(range: range));
      (j['range']! as Map<String, Object?>)['end'] = '2020-01-01T00:00:00.000Z';
      refuses(j);
    });
  });
}

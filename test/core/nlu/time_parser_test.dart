import 'package:flutter_test/flutter_test.dart';
import 'package:tiq/core/nlu/command.dart';
import 'package:tiq/core/nlu/time_parser.dart';

void main() {
  // Wednesday 16 Dec 2026, 10:40 PM.
  final now = DateTime(2026, 12, 16, 22, 40);

  ResolvedTime? r(
    String text, {
    TimeBias bias = TimeBias.daytime,
    DateTime? at,
  }) => TimeParser.resolve(
    TimeParser.extract(text, bareForIsTime: true),
    at ?? now,
    bias: bias,
  );

  test('explicit time and day', () {
    expect(r('tomorrow at 6 am')!.at, DateTime(2026, 12, 17, 6));
    expect(r('tomorrow morning 6:30')!.at, DateTime(2026, 12, 17, 6, 30));
    expect(r('today at 11 pm')!.at, DateTime(2026, 12, 16, 23));
  });

  test('no day: next time it happens', () {
    expect(r('at 11 pm')!.at, DateTime(2026, 12, 16, 23));
    expect(r('at 9 am')!.at, DateTime(2026, 12, 17, 9)); // 9 AM today passed
  });

  group('no AM/PM', () {
    test('alarms read 1–6 as morning, and say so', () {
      final t = r('at 6', bias: TimeBias.alarm)!;
      expect(t.at, DateTime(2026, 12, 17, 6));
      expect(t.assumptions.single, contains('AM assumed'));
    });
    test('reminders read 1–6 as afternoon', () {
      expect(r('tomorrow at 5')!.at, DateTime(2026, 12, 17, 17));
    });
    test('7–11 is morning, 12 is noon', () {
      expect(r('tomorrow at 9')!.at.hour, 9);
      expect(r('tomorrow at 12')!.at.hour, 12);
    });
    test('part of day decides', () {
      expect(r('tomorrow 7 in the evening')!.at.hour, 19);
      expect(r('at 2 at night')!.at, DateTime(2026, 12, 17, 2));
    });
  });

  test('after midnight, "tomorrow morning" means the coming morning', () {
    final lateNight = DateTime(2026, 12, 17, 0, 30);
    final t = r('tomorrow morning at 7', at: lateNight)!;
    expect(t.at, DateTime(2026, 12, 17, 7));
    expect(t.assumptions, isNotEmpty);
  });

  test('part of day alone uses a default and says so', () {
    final t = r('tomorrow evening')!;
    expect(t.at, DateTime(2026, 12, 17, 18));
    expect(t.assumptions.single, contains('Evening'));
  });

  group('days', () {
    test('weekday: the next one; "next" means next week', () {
      expect(r('friday')!.at, DateTime(2026, 12, 18));
      expect(r('next friday')!.at, DateTime(2026, 12, 25));
      expect(r('on wednesday')!.at, DateTime(2026, 12, 16)); // today, date only
      expect(
        r('wednesday at 9 am')!.at,
        DateTime(2026, 12, 23, 9),
      ); // today's 9 AM passed
    });
    test('day of month: this month or next', () {
      expect(r('on the 20th')!.at, DateTime(2026, 12, 20));
      expect(r('on the 5th')!.at, DateTime(2027, 1, 5));
    });
    test('calendar date rolls to next year when passed', () {
      expect(r('on 5th december')!.at, DateTime(2027, 12, 5));
      expect(r('january 3')!.at, DateTime(2027, 1, 3));
    });
    test('31st in a short month uses the last day', () {
      final feb = DateTime(2027, 2, 1, 9);
      final t = r('on the 31st', at: feb)!;
      expect(t.at, DateTime(2027, 2, 28));
      expect(t.assumptions.single, contains('last day'));
    });
    test('relative times', () {
      expect(r('in 20 minutes')!.at, DateTime(2026, 12, 16, 23));
      expect(r('in 2 hours')!.at, DateTime(2026, 12, 17, 0, 40));
    });
  });

  group('repeats', () {
    test('daily, weekly, monthly', () {
      expect(r('every day at 7 am')!.repeat, const Recurrence.daily());
      expect(
        r('every monday at 9')!.repeat,
        const Recurrence.weekly(DateTime.monday),
      );
      expect(r('every monday at 9')!.at, DateTime(2026, 12, 21, 9));
      expect(
        r('on the 5th of every month')!.repeat,
        const Recurrence.monthly(5),
      );
      expect(r('every month on the 5th')!.at, DateTime(2027, 1, 5));
    });
    test('RRULE', () {
      expect(
        const Recurrence.weekly(DateTime.friday).toRRule(),
        'FREQ=WEEKLY;BYDAY=FR',
      );
      expect(
        const Recurrence.monthly(31).toRRule(),
        'FREQ=MONTHLY;BYMONTHDAY=31,-1;BYSETPOS=1',
      );
    });
  });

  test('amounts are not times', () {
    final m = TimeParser.extract('i spent 250 on lunch');
    expect(m.isEmpty, isTrue);
    expect(TimeParser.extract('paid 500 rupees at 6 pm').hour, 6);
  });

  test('the rest keeps the words that are not time', () {
    expect(
      TimeParser.extract('remind me to call rahul tomorrow at 10 am').rest,
      'remind me to call rahul',
    );
  });
}

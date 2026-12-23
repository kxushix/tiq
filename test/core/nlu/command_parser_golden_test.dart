import 'package:flutter_test/flutter_test.dart';
import 'package:tiq/core/nlu/command.dart';
import 'package:tiq/core/nlu/command_describer.dart';
import 'package:tiq/core/nlu/command_parser.dart';

/// What the user says → what tiQ must understand.
///
/// Add every real sentence that tiQ gets wrong here first, then fix the
/// parser. "?" lines are clarification questions.
const _now = '2026-12-16 22:40'; // Wednesday, 10:40 PM

const golden = <String, List<String>>{
  // Alarms
  'set a alarm for tommorow morning 6 am': ['Alarm · Tomorrow 6:00 AM'],
  'Set an alarm for 6:30 tomorrow morning.': ['Alarm · Tomorrow 6:30 AM'],
  'Wake me up at six thirty.': ['Alarm · Tomorrow 6:30 AM'],
  'Set an alarm for 5:45 every day.': ['Alarm · Tomorrow 5:45 AM · every day'],
  'Set a gym alarm for 6 am on Monday.': ['Alarm · Mon 21 Dec, 6:00 AM · Gym'],
  'Set an alarm.': ['? What time should the alarm ring?'],
  'Set an alarm for tomorrow morning.': [
    '? What time in the morning should the alarm ring?',
  ],
  'Cancel my 6 AM alarm.': ['Cancel alarm · 6:00 AM'],
  'Turn off all alarms.': ['Cancel all alarms'],

  // Reminders
  'Remind me to call Rahul tomorrow at 10 AM.': [
    'Reminder · Call Rahul · Tomorrow 10:00 AM',
  ],
  'Remind me to call my friend tomorrow at 8.': [
    'Reminder · Call my friend · Tomorrow 8:00 AM',
  ],
  'Remind me to pay rent on the 5th of every month.': [
    'Reminder · Pay rent · Tue 5 Jan 2027, 9:00 AM · every month on the 5th',
  ],
  'Remind me in 20 minutes to check the oven.': [
    'Reminder · Check the oven · Today 11:00 PM',
  ],
  'Remind me to take medicine every night at 9.': [
    'Reminder · Take medicine · Tomorrow 9:00 PM · every day',
  ],
  'Remind me to call mom.': ['? When should I remind you to call mom?'],

  // Tasks and events
  'I need to buy groceries on Sunday.': [
    'Task · Buy groceries · due Sun 20 Dec',
  ],
  'I need to finish my Flutter project tomorrow and submit the report on Friday.':
      [
        'Task · Finish my Flutter project · due Tomorrow',
        'Task · Submit the report · due Fri 18 Dec',
      ],
  'I have a meeting tomorrow at 3 PM.': ['Event · Meeting · Tomorrow 3:00 PM'],
  'I finished the report.': ['Complete task · Report'],

  // Money
  'I spent 250 on lunch.': ['Expense · ₹250 · Food · Lunch'],
  'I spent 250 rupees on lunch today.': ['Expense · ₹250 · Food · Lunch'],
  'I paid 150 for petrol.': ['Expense · ₹150 · Travel · Petrol'],
  'I spent 120 rupees on travelling.': ['Expense · ₹120 · Travel'],
  'I received 20,000 salary today.': ['Income · ₹20,000 · Salary'],
  'I spent 500 on groceries.': ['Expense · ₹500 · Groceries'],
  'I paid 6,000 rent.': ['Expense · ₹6,000 · Rent'],
  'I spent 300 on shopping.': ['Expense · ₹300 · Shopping'],
  'I spent two hundred fifty on petrol via gpay.': [
    'Expense · ₹250 · Travel · Petrol · UPI',
  ],
  'Spent 1.5k on a doctor visit yesterday.': [
    'Expense · ₹1,500 · Health · Doctor visit · Yesterday',
  ],
  'I spent on lunch.': ['? How much did you spend?'],

  // Several requests at once
  'I spent 250 on lunch and remind me to call Rahul tomorrow at 10.': [
    'Expense · ₹250 · Food · Lunch',
    'Reminder · Call Rahul · Tomorrow 10:00 AM',
  ],

  // Habits
  'I completed my gym session today.': ['Habit done · Gym · Today'],
  'I went for a walk.': ['Habit done · Walk · Today'],

  // Questions
  'How much did I spend today?': ['Spending · Today'],
  'How much did I spend on food this month?': ['Spending · Food · This month'],
  'What are my plans for tomorrow?': ['Plan · Tomorrow'],
  'What tasks are still pending?': ['Pending tasks'],
};

void main() {
  final now = DateTime.parse(_now);
  const parser = CommandParser();

  List<String> understand(String text) => [
    for (final p in parser.parse(text, now: now))
      p.command != null
          ? CommandDescriber.describe(p.command!, now)
          : '? ${p.question}',
  ];

  golden.forEach((text, expected) {
    test(text, () => expect(understand(text), expected));
  });

  test('intent is kept, also when tiQ asks a question first', () {
    Iterable<Intent> intents(String text) =>
        parser.parse(text, now: now).map((p) => p.intent);
    expect(intents('Remind me to call mom.'), [Intent.reminderCreate]);
    expect(intents('Set an alarm.'), [Intent.alarmCreate]);
    expect(intents('I spent 250 on lunch and remind me to call Rahul at 10'), [
      Intent.expenseAdd,
      Intent.reminderCreate,
    ]);
    expect(intents('How much did I spend this month?'), [Intent.querySpending]);
  });

  test('accuracy report', () {
    final passed = golden.entries
        .where((e) => _listEquals(understand(e.key), e.value))
        .length;
    // ignore: avoid_print
    print('Golden set: $passed / ${golden.length} understood correctly');
    expect(passed, golden.length);
  });
}

bool _listEquals(List<String> a, List<String> b) =>
    a.length == b.length &&
    [for (var i = 0; i < a.length; i++) a[i] == b[i]].every((x) => x);

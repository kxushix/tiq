import 'package:flutter_test/flutter_test.dart';
import 'package:tiq/core/nlu/normalizer.dart';

void main() {
  String n(String s) => Normalizer.normalize(s);

  group('numbers', () {
    test('words become digits', () {
      expect(n('I spent two hundred fifty'), 'i spent 250');
      expect(n('two hundred and fifty five rupees'), '255 rupees');
      expect(n('twenty five thousand'), '25000');
      expect(n('a hundred rupees'), '100 rupees');
    });
    test('a time is two numbers, not one', () {
      expect(n('wake me at six thirty'), 'wake me at 6:30');
      expect(n('six thirty am'), '6:30 am');
    });
    test('scales and grouping', () {
      expect(n('20k salary'), '20000 salary');
      expect(n('1.5 lakh'), '150000');
      expect(n('Rs. 1,50,000'), '150000 rupees');
      expect(n('₹250 on lunch'), '250 rupees on lunch');
      expect(n('250 rs'), '250 rupees');
      // Indian and international grouping, every size.
      expect(n('1,000'), '1000');
      expect(n('20,000'), '20000');
      expect(n('10,00,000'), '1000000');
      expect(n('1,00,00,000'), '10000000');
      expect(n('12,34,56,789'), '123456789');
      expect(n('10,000,000'), '10000000');
      expect(n('1,234,567'), '1234567');
      // Not a grouped number: a list stays a list.
      expect(n('1,2 and 3'), '1 2 and 3');
    });
  });

  group('time forms', () {
    test('meridiem spellings', () {
      expect(n('6 a.m.'), '6 am');
      expect(n('6AM'), '6 am');
      expect(n('at 6.30 pm'), 'at 6:30 pm');
    });
    test('phrases', () {
      expect(n('half past six'), '6:30');
      expect(n('quarter to seven'), '6:45');
      expect(n('at noon'), 'at 12:00 pm');
      expect(n('in half an hour'), 'in 30 minutes');
      expect(n("at 7 o'clock"), 'at 7');
    });
  });

  test('typos, contractions, fillers, politeness', () {
    expect(
      n('Hey tiQ, can you please set an alaram for tommorow'),
      'set an alarm for tomorrow',
    );
    expect(n("um I'm done, uh"), 'i am done');
  });
}

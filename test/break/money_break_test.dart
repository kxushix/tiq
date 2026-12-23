import 'package:flutter_test/flutter_test.dart';
import 'package:tiq/core/nlu/command.dart';
import 'package:tiq/core/nlu/command_parser.dart';

void main() {
  final now = DateTime(2026, 12, 16, 22, 40);

  test('BREAK "1,00,00,000" (one crore) is stored as ₹100', () {
    final c = const CommandParser()
        .parse('I spent 1,00,00,000 on rent', now: now)
        .single
        .command;
    expect(c, isA<AddTransaction>());
    expect((c! as AddTransaction).amountPaise, 1000000000);
  });
}

import 'package:material_ui/material_ui.dart';

import '../../../../brand/tiq_brand.dart';
import '../../../../core/nlu/command.dart';
import '../../../../core/nlu/command_describer.dart';
import '../../../../core/nlu/command_parser.dart';

/// Shows what tiQ understood from [text]: one line per request, the
/// choices it made, and any question it needs answered.
class UnderstoodPanel extends StatelessWidget {
  const UnderstoodPanel({super.key, required this.text, this.now});

  final String text;

  /// For tests; defaults to the current time.
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final at = now ?? DateTime.now();
    final parsed = const CommandParser().parse(text, now: at);
    if (parsed.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'TIQ UNDERSTOOD',
          style: TextStyle(
            color: TiqColors.muted,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 8),
        for (final p in parsed) _Line(parsed: p, now: at),
        const SizedBox(height: 4),
        const Text(
          'Preview only: alarms, reminders and expenses are not saved yet.',
          style: TextStyle(color: Color(0xFF5C5C62), fontSize: 12),
        ),
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.parsed, required this.now});

  final ParsedCommand parsed;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final command = parsed.command;
    final isQuestion = command == null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: TiqColors.ink,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isQuestion
                ? TiqColors.red.withValues(alpha: 0.5)
                : const Color(0xFF2A2A2E),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              isQuestion ? Icons.help_outline : iconFor(command),
              size: 18,
              color: isQuestion ? TiqColors.red : TiqColors.paper,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isQuestion
                        ? parsed.question!
                        : CommandDescriber.describe(command, now),
                    style: const TextStyle(
                      color: TiqColors.paper,
                      fontSize: 14,
                      height: 1.35,
                    ),
                  ),
                  for (final a in parsed.assumptions)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        a,
                        style: const TextStyle(
                          color: TiqColors.muted,
                          fontSize: 12,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static IconData iconFor(Command c) => switch (c) {
    CreateAlarm() || CancelAlarm() => Icons.alarm,
    CreateReminder() => Icons.notifications_none,
    CreateTask() ||
    CompleteTask() ||
    QueryPendingTasks() => Icons.check_circle_outline,
    CreateEvent() || QueryPlan() => Icons.event_outlined,
    AddTransaction() || QuerySpending() => Icons.currency_rupee,
    MarkHabitDone() => Icons.local_fire_department_outlined,
  };
}

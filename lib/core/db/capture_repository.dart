import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

import '../logging/log.dart';
import '../nlu/command.dart';
import '../nlu/command_describer.dart';
import '../nlu/command_parser.dart';
import 'command_codec.dart';
import 'tables.dart';
import 'tiq_database.dart';

/// What the user saved from the voice sheet (or typed).
class CaptureDraft {
  const CaptureDraft({
    required this.rawText,
    required this.finalText,
    required this.input,
    this.onDevice,
  });

  /// What tiQ heard, before any edit.
  final String rawText;

  /// What the user saved. The parser reads this.
  final String finalText;

  final CaptureInput input;

  /// Voice only: recognition ran fully on the phone.
  final bool? onDevice;
}

/// One line of "what tiQ understood" for a capture.
class Understood {
  const Understood({
    required this.row,
    required this.command,
    required this.assumptions,
  });

  final Interpretation row;

  /// Decoded from [Interpretation.payload]. Null for a question, or when
  /// the payload cannot be read (logged; [Interpretation.summary] is shown).
  final Command? command;

  final List<String> assumptions;

  /// The line to show now. Built again from [command] so relative words
  /// ("Tomorrow") stay true; else the saved summary.
  String describe(DateTime now) {
    final c = command;
    return c == null ? row.summary : CommandDescriber.describe(c, now);
  }
}

/// A saved capture with everything tiQ understood from it.
class QueueEntry {
  const QueueEntry({required this.capture, required this.understood});
  final Capture capture;
  final List<Understood> understood;
}

/// Saves captures and carries out what tiQ understood, in one transaction:
/// either everything is stored, or nothing is.
class CaptureRepository {
  CaptureRepository(this._db, {DateTime Function()? clock})
    : _now = clock ?? DateTime.now;

  final TiqDatabase _db;
  final DateTime Function() _now;

  static const _area = 'DB';

  /// Stores [draft] and its [parsed] commands, and applies each command
  /// (makes the reminder, the expense …). Returns the capture id.
  ///
  /// Throws [ArgumentError] for a bad draft, or the database error. In
  /// both cases nothing is stored.
  Future<int> save(CaptureDraft draft, List<ParsedCommand> parsed) async {
    final raw = draft.rawText.trim();
    final text = draft.finalText.trim();
    if (text.isEmpty) {
      throw ArgumentError.value(draft.finalText, 'finalText', 'is empty');
    }
    if ((draft.input == CaptureInput.voice) != (draft.onDevice != null)) {
      throw ArgumentError('onDevice must be set for voice, and only for voice');
    }
    final now = _now();
    // One transaction: on any error SQLite rolls back and nothing is
    // stored. The error goes up to the caller, which logs it.
    final id = await _db.transaction(() async {
      final captureId = await _db
          .into(_db.captures)
          .insert(
            CapturesCompanion.insert(
              rawText: raw.isEmpty ? text : raw,
              finalText: text,
              input: draft.input,
              onDevice: Value(draft.onDevice),
              createdAt: now,
            ),
          );
      // Nothing understood (emoji, punctuation only): ask, never store a
      // capture that silently means nothing.
      final commands = parsed.isNotEmpty
          ? parsed
          : [
              ParsedCommand(
                intent: Intent.unknown,
                source: text,
                question: CommandParser.notUnderstood,
              ),
            ];
      for (final (i, p) in commands.indexed) {
        await _saveOne(captureId, i, p, now);
      }
      return captureId;
    });
    Log.s(_area, 'Saved capture #$id with ${parsed.length} command(s)');
    return id;
  }

  Future<void> _saveOne(
    int captureId,
    int position,
    ParsedCommand p,
    DateTime now,
  ) async {
    final command = p.command;
    final interpretationId = await _db
        .into(_db.interpretations)
        .insert(
          InterpretationsCompanion.insert(
            captureId: captureId,
            position: position,
            sourceText: p.source.trim().isEmpty ? '?' : p.source,
            intent: p.intent,
            // Set for real below, once the command has run.
            status: command == null
                ? InterpretationStatus.needsAnswer
                : InterpretationStatus.notApplied,
            payload: Value(
              command == null ? null : CommandCodec.encode(command),
            ),
            payloadVersion: Value(
              command == null ? null : CommandCodec.version,
            ),
            question: Value(command == null ? p.question ?? '?' : null),
            summary: command == null
                ? '? ${p.question ?? ''}'.trim()
                : CommandDescriber.describe(command, now),
            parserVersion: CommandParser.version,
            createdAt: now,
          ),
        );
    for (final (i, a) in p.assumptions.indexed) {
      await _db
          .into(_db.assumptions)
          .insert(
            AssumptionsCompanion.insert(
              interpretationId: interpretationId,
              position: i,
              body: a,
            ),
          );
    }
    if (command == null) {
      Log.d(_area, '#$interpretationId ${p.intent.name}: asks "${p.question}"');
      return;
    }
    final status = await _apply(command, interpretationId, now);
    await (_db.update(_db.interpretations)
          ..where((t) => t.id.equals(interpretationId)))
        .write(InterpretationsCompanion(status: Value(status)));
    Log.d(_area, '#$interpretationId ${p.intent.name}: ${status.name}');
  }

  /// Carries out one command. Returns what happened.
  Future<InterpretationStatus> _apply(
    Command c,
    int interpretationId,
    DateTime now,
  ) async {
    final from = Value(interpretationId);
    switch (c) {
      case CreateAlarm():
        await _db
            .into(_db.alarms)
            .insert(
              AlarmsCompanion.insert(
                interpretationId: from,
                ringAt: c.at,
                rrule: Value(c.repeat?.toRRule()),
                label: Value(c.label),
                createdAt: now,
                updatedAt: now,
              ),
            );
      case CancelAlarm():
        final alarms = await _db.select(_db.alarms).get();
        final ids = [
          for (final a in alarms)
            if (c.all ||
                (a.ringAt.hour == c.hour && a.ringAt.minute == c.minute))
              a.id,
        ];
        if (ids.isEmpty) return InterpretationStatus.noMatch;
        // Hard delete: cancelling an alarm removes it.
        await (_db.delete(_db.alarms)..where((t) => t.id.isIn(ids))).go();
      case CreateReminder():
        await _db
            .into(_db.reminders)
            .insert(
              RemindersCompanion.insert(
                interpretationId: from,
                title: c.title,
                dueAt: c.at,
                rrule: Value(c.repeat?.toRRule()),
                createdAt: now,
                updatedAt: now,
              ),
            );
      case CreateTask():
        await _db
            .into(_db.tasks)
            .insert(
              TasksCompanion.insert(
                interpretationId: from,
                title: c.title,
                dueAt: Value(c.due),
                dueHasTime: Value(c.due != null && c.dueHasTime),
                createdAt: now,
                updatedAt: now,
              ),
            );
      case CompleteTask():
        final pending = await (_db.select(
          _db.tasks,
        )..where((t) => t.completedAt.isNull())).get();
        // Whole words only, in Dart: "art" must not match "Start", and
        // % or _ are plain characters, not SQL wildcards.
        final matches = [
          for (final t in pending)
            if (wordsMatch(c.query, t.title)) t,
        ];
        // Exactly one match, or nothing: never complete the wrong task.
        if (matches.length != 1) return InterpretationStatus.noMatch;
        await (_db.update(
          _db.tasks,
        )..where((t) => t.id.equals(matches.single.id))).write(
          TasksCompanion(completedAt: Value(now), updatedAt: Value(now)),
        );
      case CreateEvent():
        await _db
            .into(_db.events)
            .insert(
              EventsCompanion.insert(
                interpretationId: from,
                title: c.title,
                startAt: c.start,
                createdAt: now,
                updatedAt: now,
              ),
            );
      case AddTransaction():
        await _db
            .into(_db.transactions)
            .insert(
              TransactionsCompanion.insert(
                interpretationId: from,
                type: c.type,
                amountPaise: c.amountPaise,
                currency: Value(c.currency),
                category: c.category,
                description: Value(c.description),
                paymentMethod: Value(c.paymentMethod),
                occurredOn: LocalDay.of(c.date),
                createdAt: now,
                updatedAt: now,
              ),
            );
      case MarkHabitDone():
        final habitId = await _habitId(c.habit, now);
        final day = LocalDay.of(c.date);
        final already =
            await (_db.select(_db.habitLogs)
                  ..where((t) => t.habitId.equals(habitId) & t.day.equals(day)))
                .getSingleOrNull();
        // Done twice on one day counts once. A plain insert, so any other
        // broken rule still throws instead of being ignored.
        if (already == null) {
          await _db
              .into(_db.habitLogs)
              .insert(
                HabitLogsCompanion.insert(
                  habitId: habitId,
                  day: day,
                  interpretationId: from,
                  createdAt: now,
                ),
              );
        }
      case QuerySpending() || QueryPlan() || QueryPendingTasks():
        // Questions about the data change nothing.
        return InterpretationStatus.notApplied;
    }
    return InterpretationStatus.applied;
  }

  Future<int> _habitId(String name, DateTime now) async {
    final existing = await (_db.select(
      _db.habits,
    )..where((t) => t.name.equals(name))).getSingleOrNull();
    if (existing != null) return existing.id;
    return _db
        .into(_db.habits)
        .insert(HabitsCompanion.insert(name: name, createdAt: now));
  }

  /// All captures, newest first, with what tiQ understood. Updates on
  /// every change.
  Stream<List<QueueEntry>> watchQueue() {
    final query =
        _db.select(_db.captures).join([
          leftOuterJoin(
            _db.interpretations,
            _db.interpretations.captureId.equalsExp(_db.captures.id),
          ),
          leftOuterJoin(
            _db.assumptions,
            _db.assumptions.interpretationId.equalsExp(_db.interpretations.id),
          ),
        ])..orderBy([
          OrderingTerm.desc(_db.captures.createdAt),
          OrderingTerm.desc(_db.captures.id),
          OrderingTerm.asc(_db.interpretations.position),
          OrderingTerm.asc(_db.assumptions.position),
        ]);
    return query.watch().map(_group);
  }

  List<QueueEntry> _group(List<TypedResult> rows) {
    final captures = <int, Capture>{};
    final interpretations = <int, List<Interpretation>>{};
    final assumptions = <int, List<String>>{};
    for (final row in rows) {
      final c = row.readTable(_db.captures);
      captures[c.id] = c;
      final i = row.readTableOrNull(_db.interpretations);
      if (i == null) continue;
      final list = interpretations.putIfAbsent(c.id, () => []);
      if (list.isEmpty || list.last.id != i.id) list.add(i);
      final a = row.readTableOrNull(_db.assumptions);
      if (a != null) assumptions.putIfAbsent(i.id, () => []).add(a.body);
    }
    return [
      for (final c in captures.values)
        QueueEntry(
          capture: c,
          understood: [
            for (final i in interpretations[c.id] ?? const <Interpretation>[])
              Understood(
                row: i,
                command: _decode(i),
                assumptions: assumptions[i.id] ?? const [],
              ),
          ],
        ),
    ];
  }

  static Command? _decode(Interpretation i) {
    final payload = i.payload;
    if (payload == null) return null;
    try {
      return CommandCodec.decode(
        payload,
        payloadVersion: i.payloadVersion ?? 0,
      );
    } on FormatException catch (e, st) {
      Log.e(_area, 'Interpretation #${i.id} payload unreadable', e, st);
      return null;
    }
  }
}

/// True when every word of [query] is a whole word of [title], ignoring
/// case. Words are letters and digits in any script, so "राहुल" counts.
@visibleForTesting
bool wordsMatch(String query, String title) {
  final word = RegExp(r'[\p{L}\p{N}]+', unicode: true);
  Set<String> words(String s) =>
      word.allMatches(s.toLowerCase()).map((m) => m[0]!).toSet();
  final wanted = words(query);
  return wanted.isNotEmpty && words(title).containsAll(wanted);
}

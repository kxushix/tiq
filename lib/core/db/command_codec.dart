import 'dart:convert';

import '../nlu/command.dart';

/// [Command] ↔ JSON for `interpretations.payload`.
///
/// The only code that writes or reads a payload. Every payload has a `kind`
/// and the fields of that command, nothing else. Decoding is strict: a
/// missing field, a wrong type or an unknown kind throws [FormatException],
/// so bad data is never shown as if it were real.
///
/// Instants are ISO-8601 in UTC; they decode back to local time. Change
/// the shape → raise [version] and keep decoding the old one.
abstract final class CommandCodec {
  static const version = 1;

  static String encode(Command c) => jsonEncode(toJson(c));

  static Command decode(String payload, {int payloadVersion = version}) {
    if (payloadVersion != version) {
      throw FormatException('Unknown payload version $payloadVersion');
    }
    final Object? json = jsonDecode(payload);
    if (json is! Map<String, Object?>) {
      throw const FormatException('Payload is not a JSON object');
    }
    return fromJson(json);
  }

  static Map<String, Object?> toJson(Command c) => switch (c) {
    CreateAlarm() => {
      'kind': 'createAlarm',
      'at': _instant(c.at),
      'repeat': c.repeat?.toRRule(),
      'label': c.label,
    },
    CancelAlarm() => {
      'kind': 'cancelAlarm',
      'hour': c.hour,
      'minute': c.minute,
      'all': c.all,
    },
    CreateReminder() => {
      'kind': 'createReminder',
      'title': c.title,
      'at': _instant(c.at),
      'repeat': c.repeat?.toRRule(),
    },
    CreateTask() => {
      'kind': 'createTask',
      'title': c.title,
      'due': c.due == null ? null : _instant(c.due!),
      'dueHasTime': c.dueHasTime,
    },
    CompleteTask() => {'kind': 'completeTask', 'query': c.query},
    CreateEvent() => {
      'kind': 'createEvent',
      'title': c.title,
      'start': _instant(c.start),
    },
    AddTransaction() => {
      'kind': 'addTransaction',
      'type': c.type.name,
      'amountPaise': c.amountPaise,
      'currency': c.currency,
      'category': c.category,
      'description': c.description,
      'date': _instant(c.date),
      'paymentMethod': c.paymentMethod,
    },
    QuerySpending() => {
      'kind': 'querySpending',
      'range': _range(c.range),
      'category': c.category,
    },
    QueryPlan() => {'kind': 'queryPlan', 'range': _range(c.range)},
    QueryPendingTasks() => {'kind': 'queryPendingTasks'},
    MarkHabitDone() => {
      'kind': 'markHabitDone',
      'habit': c.habit,
      'date': _instant(c.date),
    },
  };

  static Command fromJson(Map<String, Object?> j) {
    final r = _Reader(j);
    final Command c = switch (r.string('kind')) {
      'createAlarm' => CreateAlarm(
        at: r.instant('at'),
        repeat: r.recurrenceOrNull('repeat'),
        label: r.stringOrNull('label'),
      ),
      'cancelAlarm' => CancelAlarm(
        hour: r.intOrNull('hour'),
        minute: r.integer('minute'),
        all: r.boolean('all'),
      ),
      'createReminder' => CreateReminder(
        title: r.string('title'),
        at: r.instant('at'),
        repeat: r.recurrenceOrNull('repeat'),
      ),
      'createTask' => CreateTask(
        title: r.string('title'),
        due: r.instantOrNull('due'),
        dueHasTime: r.boolean('dueHasTime'),
      ),
      'completeTask' => CompleteTask(query: r.string('query')),
      'createEvent' => CreateEvent(
        title: r.string('title'),
        start: r.instant('start'),
      ),
      'addTransaction' => AddTransaction(
        type: r.oneOf('type', TransactionType.values),
        amountPaise: r.integer('amountPaise'),
        currency: r.string('currency'),
        category: r.string('category'),
        description: r.stringOrNull('description'),
        date: r.instant('date'),
        paymentMethod: r.stringOrNull('paymentMethod'),
      ),
      'querySpending' => QuerySpending(
        range: r.range('range'),
        category: r.stringOrNull('category'),
      ),
      'queryPlan' => QueryPlan(range: r.range('range')),
      'queryPendingTasks' => const QueryPendingTasks(),
      'markHabitDone' => MarkHabitDone(
        habit: r.string('habit'),
        date: r.instant('date'),
      ),
      final kind => throw FormatException('Unknown command kind "$kind"'),
    };
    r.done();
    return c;
  }

  static String _instant(DateTime t) => t.toUtc().toIso8601String();

  static Map<String, Object?> _range(DateRange r) => {
    'start': _instant(r.start),
    'end': _instant(r.end),
    'label': r.label,
  };
}

/// Reads one JSON object strictly, and checks that every key was used.
class _Reader {
  _Reader(this._json);

  final Map<String, Object?> _json;
  final _used = <String>{};

  T _get<T>(String key) {
    _used.add(key);
    if (!_json.containsKey(key)) {
      throw FormatException('Missing "$key"');
    }
    final value = _json[key];
    if (value is! T) {
      throw FormatException('"$key" is ${value.runtimeType}, expected $T');
    }
    return value;
  }

  String string(String key) {
    final s = _get<String>(key);
    if (s.trim().isEmpty) throw FormatException('"$key" is empty');
    return s;
  }

  String? stringOrNull(String key) =>
      _get<String?>(key) == null ? null : string(key);

  int integer(String key) => _get<int>(key);
  int? intOrNull(String key) => _get<int?>(key);
  bool boolean(String key) => _get<bool>(key);

  DateTime instant(String key) {
    final t = DateTime.tryParse(string(key));
    if (t == null || !t.isUtc) {
      throw FormatException('"$key" is not a UTC ISO-8601 time');
    }
    return t.toLocal();
  }

  DateTime? instantOrNull(String key) =>
      _get<String?>(key) == null ? null : instant(key);

  T oneOf<T extends Enum>(String key, List<T> values) {
    final name = string(key);
    for (final v in values) {
      if (v.name == name) return v;
    }
    throw FormatException('"$key" has unknown value "$name"');
  }

  Recurrence? recurrenceOrNull(String key) {
    if (_get<String?>(key) == null) return null;
    final rule = string(key);
    final weekly = RegExp(r'^FREQ=WEEKLY;BYDAY=(MO|TU|WE|TH|FR|SA|SU)$');
    final monthly = RegExp(
      r'^FREQ=MONTHLY;BYMONTHDAY=([1-9]|[12][0-9]|3[01])(,-1;BYSETPOS=1)?$',
    );
    const days = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];
    final Recurrence r;
    if (rule == 'FREQ=DAILY') {
      r = const Recurrence.daily();
    } else if (weekly.firstMatch(rule) case final m?) {
      r = Recurrence.weekly(days.indexOf(m[1]!) + 1);
    } else if (monthly.firstMatch(rule) case final m?) {
      r = Recurrence.monthly(int.parse(m[1]!));
    } else {
      throw FormatException('"$key" is an unknown RRULE "$rule"');
    }
    // Only accept exactly what toRRule writes.
    if (r.toRRule() != rule) {
      throw FormatException('"$key" RRULE "$rule" is not canonical');
    }
    return r;
  }

  DateRange range(String key) {
    final inner = _Reader(_get<Map<String, Object?>>(key));
    final range = DateRange(
      inner.instant('start'),
      inner.instant('end'),
      inner.string('label'),
    );
    inner.done();
    if (!range.end.isAfter(range.start)) {
      throw FormatException('"$key" ends before it starts');
    }
    return range;
  }

  /// Unknown keys mean the payload is not what this version wrote.
  void done() {
    final extra = _json.keys.where((k) => !_used.contains(k)).toList();
    if (extra.isNotEmpty) {
      throw FormatException('Unknown key(s): ${extra.join(', ')}');
    }
  }
}

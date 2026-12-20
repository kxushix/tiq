import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../logging/log.dart';
import '../nlu/command.dart';
import 'tables.dart';

part 'tiq_database.g.dart';

/// The one local database. Offline, on the phone, never synced.
///
/// Schema changes: raise [schemaVersion], add a step in [migration], then run
/// `fvm dart run drift_dev make-migrations`. It saves the new schema in
/// `drift_schemas/` and writes a test that proves old data survives.
@DriftDatabase(
  tables: [
    Captures,
    Interpretations,
    Assumptions,
    Reminders,
    Alarms,
    Tasks,
    Events,
    Transactions,
    Habits,
    HabitLogs,
  ],
)
class TiqDatabase extends _$TiqDatabase {
  TiqDatabase(super.e);

  /// The database file on the phone.
  factory TiqDatabase.onDevice() => TiqDatabase(
    driftDatabase(
      name: 'tiq',
      native: const DriftNativeOptions(shareAcrossIsolates: true),
    ),
  );

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      Log.i('DB', 'Creating schema v$schemaVersion');
      await m.createAll();
    },
    onUpgrade: (m, from, to) async {
      // No upgrades yet. Each future version adds its step here.
      throw StateError('No migration from v$from to v$to');
    },
    beforeOpen: (details) async {
      // SQLite ignores foreign keys unless asked, on every connection.
      await customStatement('PRAGMA foreign_keys = ON');
      Log.d(
        'DB',
        'Open, schema v${details.versionNow}'
            '${details.wasCreated ? ' (new)' : ''}',
      );
    },
  );
}

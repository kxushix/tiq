import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/db/capture_repository.dart';
import '../../../core/logging/log.dart';
import '../../../core/nlu/command_parser.dart';

enum QueueStatus { loading, ready, error }

class QueueState {
  const QueueState({
    this.status = QueueStatus.loading,
    this.entries = const [],
    this.saveFailed = false,
  });

  final QueueStatus status;

  /// Newest first.
  final List<QueueEntry> entries;

  /// The last save did not reach the database; nothing was stored.
  final bool saveFailed;

  QueueState copyWith({
    QueueStatus? status,
    List<QueueEntry>? entries,
    bool? saveFailed,
  }) => QueueState(
    status: status ?? this.status,
    entries: entries ?? this.entries,
    saveFailed: saveFailed ?? this.saveFailed,
  );
}

/// The home queue: everything the user saved, live from the database.
class QueueCubit extends Cubit<QueueState> {
  QueueCubit(
    this._repository, {
    this._parser = const CommandParser(),
    @visibleForTesting DateTime Function()? clock,
  }) : _now = clock ?? DateTime.now,
       super(const QueueState()) {
    _sub = _repository.watchQueue().listen(
      (entries) =>
          emit(state.copyWith(status: QueueStatus.ready, entries: entries)),
      onError: (Object e, StackTrace st) {
        Log.e(_area, 'Queue could not load', e, st);
        emit(state.copyWith(status: QueueStatus.error));
      },
    );
  }

  final CaptureRepository _repository;
  final CommandParser _parser;
  final DateTime Function() _now;
  late final StreamSubscription<List<QueueEntry>> _sub;

  static const _area = 'Queue';

  /// The time used to draw "Tomorrow", "Today" … in the list.
  DateTime get now => _now();

  /// Understands [draft] and stores it. The list updates from the
  /// database by itself.
  ///
  /// Still saves after the home screen is gone (the user did tap Save),
  /// but no longer updates the closed screen.
  Future<void> save(CaptureDraft draft) async {
    if (!isClosed) emit(state.copyWith(saveFailed: false));
    try {
      final parsed = _parser.parse(draft.finalText, now: _now(), log: true);
      await _repository.save(draft, parsed);
    } on Object catch (e, st) {
      Log.e(_area, 'Save failed', e, st);
      if (!isClosed) emit(state.copyWith(saveFailed: true));
    }
  }

  @override
  Future<void> close() async {
    await _sub.cancel();
    return super.close();
  }
}

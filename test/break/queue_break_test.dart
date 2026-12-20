import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiq/core/db/capture_repository.dart';
import 'package:tiq/core/db/tables.dart';
import 'package:tiq/core/db/tiq_database.dart';
import 'package:tiq/features/queue/cubit/queue_cubit.dart';

void main() {
  final now = DateTime(2026, 12, 16, 22, 40);

  test('BREAK QueueCubit.save after close throws StateError '
      '(emit before the try block, no isClosed check)', () async {
    final db = TiqDatabase(NativeDatabase.memory());
    final cubit = QueueCubit(
      CaptureRepository(db, clock: () => now),
      clock: () => now,
    );
    await cubit.close();
    await expectLater(
      cubit.save(
        const CaptureDraft(
          rawText: 'I spent 250 on lunch',
          finalText: 'I spent 250 on lunch',
          input: CaptureInput.typed,
        ),
      ),
      completes,
    );
    await db.close();
  });
}

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiq/core/speech/endpointer.dart';
import 'package:tiq/core/speech/speech_service.dart';
import 'package:tiq/features/voice_capture/presentation/cubit/voice_capture_cubit.dart';
import 'package:tiq/features/voice_capture/presentation/cubit/voice_capture_state.dart';

import '../../support/fake_speech_service.dart';

void main() {
  late FakeSpeechService speech;
  late VoiceCaptureCubit cubit;

  setUp(() {
    speech = FakeSpeechService();
    cubit = VoiceCaptureCubit(speech);
  });
  tearDown(() => cubit.close());

  Future<void> flush() => Future<void>.delayed(Duration.zero);

  group('background noise', () {
    late DateTime now;
    late VoiceCaptureCubit c;

    setUp(() async {
      now = DateTime(2026, 12, 16, 18);
      c = VoiceCaptureCubit(
        speech,
        clock: () => now,
        tickInterval: const Duration(hours: 1),
      );
      await c.start();
      speech.emit(SpeechStarted(onDevice: false));
      await flush();
    });
    tearDown(() => c.close());

    Future<void> level(double v, {int times = 1}) async {
      for (var i = 0; i < times; i++) {
        now = now.add(const Duration(milliseconds: 50));
        speech.emit(SpeechLevel(level: v));
      }
      await flush();
    }

    test('traffic after the user finishes does not keep tiQ waiting', () async {
      await level(0.05, times: 10);
      await level(0.9, times: 10); // user speaks
      speech.emit(
        SpeechPartial(text: 'remind me to call Rahul tomorrow at 10'),
      );
      await flush();
      await level(0.55, times: 60); // 3 s of traffic, no user voice
      c.tick();
      await flush();
      expect(c.state.status, VoiceCaptureStatus.finishing);
    });

    test('a segment heard without the user is dropped', () async {
      await level(0.9, times: 5);
      speech.emit(SpeechSegment(text: 'remind me to call Rahul'));
      await flush();
      await level(0.05, times: 20);
      await level(0.35, times: 10); // someone talking far away
      speech.emit(SpeechSegment(text: 'are you coming to the party'));
      await flush();
      expect(c.state.liveText, isNot(contains('party')));
    });

    test('the first segment is kept even when the user is quiet', () async {
      await level(0.05, times: 10);
      speech.emit(SpeechSegment(text: 'buy milk'));
      await flush();
      expect(c.state.liveText.toLowerCase(), contains('buy milk'));
    });
  });

  group('start watchdog', () {
    test('shows an error when the recogniser never starts', () {
      fakeAsync((async) {
        final c = VoiceCaptureCubit(speech);
        c.start();
        async.flushMicrotasks();
        expect(c.state.status, VoiceCaptureStatus.preparing);

        async.elapse(VoiceCaptureCubit.startTimeout);
        expect(c.state.status, VoiceCaptureStatus.error);
        expect(c.state.errorCode, SpeechErrorCode.notAvailable);
        expect(speech.calls, ['start', 'cancel']);
        c.close();
        async.flushMicrotasks();
      });
    });

    test('does nothing once the recogniser has started', () {
      fakeAsync((async) {
        final c = VoiceCaptureCubit(speech);
        c.start();
        async.flushMicrotasks();
        speech.emit(SpeechStarted(onDevice: false));
        async.flushMicrotasks();

        async.elapse(VoiceCaptureCubit.startTimeout);
        expect(c.state.status, isNot(VoiceCaptureStatus.error));
        expect(speech.calls, isNot(contains('cancel')));
        c.cancel();
        c.close();
        async.flushMicrotasks();
      });
    });
  });

  test('streams partial text, then formats the final text', () async {
    await cubit.start();
    expect(speech.calls, ['start']);
    expect(cubit.state.status, VoiceCaptureStatus.preparing);

    speech.emit(SpeechStarted(onDevice: true));
    await flush();
    expect(cubit.state.status, VoiceCaptureStatus.listening);
    expect(cubit.state.onDevice, isTrue);

    speech.emit(SpeechPartial(text: 'i spent 250'));
    await flush();
    expect(cubit.state.liveText, 'i spent 250');

    speech.emit(SpeechFinal(text: 'i spent 250 on lunch'));
    speech.emit(SpeechEnded());
    await flush();
    expect(cubit.state.status, VoiceCaptureStatus.result);
    expect(cubit.state.resultText, 'I spent 250 on lunch.');
  });

  test(
    'keeps the partial text when the session ends without a final',
    () async {
      await cubit.start();
      speech.emit(SpeechStarted(onDevice: false));
      speech.emit(SpeechPartial(text: 'buy milk'));
      speech.emit(SpeechEnded());
      await flush();
      expect(cubit.state.status, VoiceCaptureStatus.result);
      expect(cubit.state.resultText, 'Buy milk.');
    },
  );

  test('reports a recogniser failure', () async {
    await cubit.start();
    speech.emit(SpeechStarted(onDevice: true));
    speech.emit(SpeechFailure(code: SpeechErrorCode.noMatch, message: ''));
    speech.emit(SpeechEnded());
    await flush();
    expect(cubit.state.status, VoiceCaptureStatus.error);
    expect(cubit.state.errorCode, SpeechErrorCode.noMatch);
  });

  test('asks for permission once, and stops when it is refused', () async {
    speech = FakeSpeechService(
      permission: SpeechPermission.notDetermined,
      permissionAfterRequest: SpeechPermission.permanentlyDenied,
    );
    cubit = VoiceCaptureCubit(speech);
    await cubit.start();
    expect(speech.calls, ['requestPermission']);
    expect(cubit.state.status, VoiceCaptureStatus.permissionDenied);
    expect(cubit.state.permission, SpeechPermission.permanentlyDenied);
  });

  test('toggle stops a running session and waits for the final text', () async {
    await cubit.start();
    speech.emit(SpeechStarted(onDevice: true));
    await flush();
    await cubit.toggle();
    expect(speech.calls.last, 'stop');
    expect(cubit.state.status, VoiceCaptureStatus.finishing);
  });

  test('ignores late events after cancel', () async {
    await cubit.start();
    await cubit.cancel();
    speech.emit(SpeechFinal(text: 'late'));
    await flush();
    expect(cubit.state.status, VoiceCaptureStatus.idle);
  });

  group('pauses', () {
    late DateTime now;
    void wait(int ms) => now = now.add(Duration(milliseconds: ms));

    setUp(() async {
      await cubit.close();
      now = DateTime(2026);
      cubit = VoiceCaptureCubit(
        speech,
        clock: () => now,
        tickInterval: const Duration(hours: 1), // ticks are driven by hand
      );
      await cubit.start();
      speech.emit(SpeechStarted(onDevice: true));
      await flush();
    });

    test('a short pause after an unfinished phrase does not stop', () async {
      speech.emit(SpeechPartial(text: 'remind me to'));
      await flush();
      wait(2500); // longer than the finished-sentence pause
      cubit.tick();
      expect(cubit.state.status, VoiceCaptureStatus.listening);
      expect(cubit.state.isPausing, isTrue);
      expect(speech.calls, isNot(contains('stop')));
    });

    test('segments across pauses join into one sentence', () async {
      speech.emit(SpeechSegment(text: 'Remind me to.'));
      speech.emit(SpeechSegment(text: 'Call Rahul.'));
      speech.emit(SpeechPartial(text: 'tomorrow at 10'));
      await flush();
      expect(cubit.state.liveText, 'Remind me to call Rahul tomorrow at 10');

      await cubit.stop();
      speech.emit(SpeechFinal(text: 'tomorrow at 10'));
      speech.emit(SpeechEnded());
      await flush();
      expect(cubit.state.resultText, 'Remind me to call Rahul tomorrow at 10.');
    });

    test('stops by itself after a finished sentence and a pause', () async {
      speech.emit(SpeechPartial(text: 'I spent 250 on lunch'));
      await flush();
      wait(const Endpointer().completePause.inMilliseconds);
      cubit.tick();
      expect(speech.calls.last, 'stop');
      expect(cubit.state.status, VoiceCaptureStatus.finishing);
    });

    test('voice level resets the pause even before new words arrive', () async {
      speech.emit(SpeechPartial(text: 'I spent 250 on lunch'));
      await flush();
      wait(1800);
      speech.emit(SpeechLevel(level: 0.8)); // still talking
      await flush();
      wait(1800);
      cubit.tick();
      expect(cubit.state.status, VoiceCaptureStatus.listening);
    });

    test('final text may be empty when all words came as segments', () async {
      speech.emit(SpeechSegment(text: 'buy milk'));
      await flush();
      await cubit.stop();
      speech.emit(SpeechFinal(text: ''));
      speech.emit(SpeechEnded());
      await flush();
      expect(cubit.state.resultText, 'Buy milk.');
    });

    test('stops after the no-speech timeout when nothing is said', () async {
      wait(const Endpointer().noSpeechTimeout.inMilliseconds);
      cubit.tick();
      expect(speech.calls.last, 'stop');
    });
  });
}

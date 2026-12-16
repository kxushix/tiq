import 'package:flutter_test/flutter_test.dart';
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
}

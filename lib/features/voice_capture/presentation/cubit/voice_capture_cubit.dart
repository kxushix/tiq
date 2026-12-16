import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/speech/speech_service.dart';
import '../../../../core/speech/transcript_formatter.dart';
import 'voice_capture_state.dart';

/// Drives one tap → speak → text capture.
///
/// All OS details stay behind [SpeechService]; this class only turns
/// speech events into UI state.
class VoiceCaptureCubit extends Cubit<VoiceCaptureState> {
  VoiceCaptureCubit(this._speech) : super(const VoiceCaptureState()) {
    _sub = _speech.events.listen(_onEvent);
  }

  final SpeechService _speech;
  late final StreamSubscription<SpeechEvent> _sub;

  /// Mic button: starts when idle, stops when recording.
  Future<void> toggle() async {
    if (state.isRecording) return stop();
    if (state.status == VoiceCaptureStatus.finishing) return;
    return start();
  }

  Future<void> start() async {
    emit(const VoiceCaptureState(status: VoiceCaptureStatus.preparing));

    var permission = await _speech.checkPermission();
    if (permission == SpeechPermission.notDetermined ||
        permission == SpeechPermission.denied) {
      permission = await _speech.requestPermission();
    }
    if (isClosed) return;
    if (permission != SpeechPermission.granted) {
      emit(
        VoiceCaptureState(
          status: VoiceCaptureStatus.permissionDenied,
          permission: permission,
        ),
      );
      return;
    }
    // The cubit may have been stopped while the prompt was open.
    if (state.status != VoiceCaptureStatus.preparing) return;
    await _speech.start();
  }

  Future<void> stop() async {
    if (state.status == VoiceCaptureStatus.preparing) {
      await cancel();
      return;
    }
    if (state.status != VoiceCaptureStatus.listening) return;
    emit(state.copyWith(status: VoiceCaptureStatus.finishing, level: 0));
    await _speech.stop();
  }

  Future<void> cancel() async {
    await _speech.cancel();
    if (!isClosed) emit(const VoiceCaptureState());
  }

  /// Keeps the user's manual edits to the final text.
  void editResult(String text) {
    if (state.status == VoiceCaptureStatus.result) {
      emit(state.copyWith(resultText: text));
    }
  }

  Future<void> openSettings() => _speech.openAppSettings();

  void _onEvent(SpeechEvent event) {
    if (isClosed) return;
    final s = state;
    final active =
        s.status == VoiceCaptureStatus.preparing ||
        s.status == VoiceCaptureStatus.listening ||
        s.status == VoiceCaptureStatus.finishing;
    if (!active) return; // Late events from a cancelled session.

    switch (event) {
      case SpeechStarted(:final onDevice):
        emit(
          s.copyWith(status: VoiceCaptureStatus.listening, onDevice: onDevice),
        );
      case SpeechLevel(:final level):
        if (s.status == VoiceCaptureStatus.listening) {
          emit(s.copyWith(level: level));
        }
      case SpeechPartial(:final text):
        emit(s.copyWith(liveText: text));
      case SpeechFinal(:final text):
        _finishWith(text);
      case SpeechFailure(:final code):
        emit(
          s.copyWith(
            status: VoiceCaptureStatus.error,
            errorCode: code,
            level: 0,
          ),
        );
      case SpeechEnded():
        // Ended with no final and no failure: keep what we heard, if anything.
        if (s.liveText.trim().isNotEmpty) {
          _finishWith(s.liveText);
        } else {
          emit(
            s.copyWith(
              status: VoiceCaptureStatus.error,
              errorCode: SpeechErrorCode.noMatch,
              level: 0,
            ),
          );
        }
    }
  }

  void _finishWith(String raw) {
    final text = TranscriptFormatter.format(raw);
    if (text.isEmpty) {
      emit(
        state.copyWith(
          status: VoiceCaptureStatus.error,
          errorCode: SpeechErrorCode.noMatch,
          level: 0,
        ),
      );
      return;
    }
    emit(
      state.copyWith(
        status: VoiceCaptureStatus.result,
        liveText: raw,
        resultText: text,
        level: 0,
      ),
    );
  }

  @override
  Future<void> close() async {
    await _sub.cancel();
    if (state.isRecording || state.status == VoiceCaptureStatus.finishing) {
      await _speech.cancel();
    }
    return super.close();
  }
}

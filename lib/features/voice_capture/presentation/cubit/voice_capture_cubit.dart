import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/speech/endpointer.dart';
import '../../../../core/speech/speech_service.dart';
import '../../../../core/speech/transcript_formatter.dart';
import 'voice_capture_state.dart';

/// Drives one tap → speak → text capture.
///
/// The native recogniser keeps listening through pauses and reports each
/// stretch of speech as a segment. This cubit joins the segments and uses
/// the [Endpointer] to decide when the user is done, then stops.
/// The user can always tap to stop earlier.
class VoiceCaptureCubit extends Cubit<VoiceCaptureState> {
  VoiceCaptureCubit(
    this._speech, {
    this._endpointer = const Endpointer(),
    @visibleForTesting DateTime Function()? clock,
    @visibleForTesting this._tickInterval = const Duration(milliseconds: 100),
  }) : _now = clock ?? DateTime.now,
       super(const VoiceCaptureState()) {
    _sub = _speech.events.listen(_onEvent);
  }

  final SpeechService _speech;
  final Endpointer _endpointer;
  final DateTime Function() _now;
  final Duration _tickInterval;
  late final StreamSubscription<SpeechEvent> _sub;

  /// Finished stretches of speech in this session.
  final _segments = <String>[];

  /// Words of the stretch being spoken now.
  String _partial = '';

  DateTime _lastActivity = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _ticker;

  /// Mic button: starts when idle, stops when recording.
  Future<void> toggle() async {
    if (state.isRecording) return stop();
    if (state.status == VoiceCaptureStatus.finishing) return;
    return start();
  }

  Future<void> start() async {
    _resetSession();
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
    // The user may have cancelled while the prompt was open.
    if (state.status != VoiceCaptureStatus.preparing) return;
    await _speech.start();
  }

  Future<void> stop() async {
    if (state.status == VoiceCaptureStatus.preparing) {
      await cancel();
      return;
    }
    if (state.status != VoiceCaptureStatus.listening) return;
    _stopTicker();
    emit(
      state.copyWith(
        status: VoiceCaptureStatus.finishing,
        level: 0,
        pauseProgress: 0,
      ),
    );
    await _speech.stop();
  }

  Future<void> cancel() async {
    _resetSession();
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

  /// Text heard so far, joined across pauses.
  String get _liveText => TranscriptFormatter.join([..._segments, _partial]);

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
        _lastActivity = _now();
        _startTicker();
        emit(
          s.copyWith(status: VoiceCaptureStatus.listening, onDevice: onDevice),
        );
      case SpeechLevel(:final level):
        if (s.status != VoiceCaptureStatus.listening) return;
        if (level >= _endpointer.voiceLevel) _lastActivity = _now();
        emit(s.copyWith(level: level));
      case SpeechPartial(:final text):
        _partial = text;
        _lastActivity = _now();
        emit(s.copyWith(liveText: _liveText, pauseProgress: 0));
      case SpeechSegment(:final text):
        _segments.add(text);
        _partial = '';
        _lastActivity = _now();
        emit(s.copyWith(liveText: _liveText, pauseProgress: 0));
      case SpeechFinal(:final text):
        _partial = text;
        _finish();
      case SpeechFailure(:final code):
        _stopTicker();
        emit(
          s.copyWith(
            status: VoiceCaptureStatus.error,
            errorCode: code,
            level: 0,
          ),
        );
      case SpeechEnded():
        // Ended with no final and no failure: keep what we heard, if anything.
        _finish();
    }
  }

  /// Checks the current pause against the endpointer.
  @visibleForTesting
  void tick() {
    if (isClosed || state.status != VoiceCaptureStatus.listening) return;
    final silence = _now().difference(_lastActivity);
    final needed = _endpointer.requiredSilence(_liveText);
    if (silence >= needed) {
      stop();
      return;
    }
    final progress = silence.inMilliseconds / needed.inMilliseconds;
    // Avoid a rebuild every tick for tiny changes.
    if ((progress - state.pauseProgress).abs() >= 0.05) {
      emit(state.copyWith(pauseProgress: progress));
    }
  }

  void _finish() {
    _stopTicker();
    final text = TranscriptFormatter.format(_liveText);
    if (text.isEmpty) {
      emit(
        state.copyWith(
          status: VoiceCaptureStatus.error,
          errorCode: SpeechErrorCode.noMatch,
          level: 0,
          pauseProgress: 0,
        ),
      );
      return;
    }
    emit(
      state.copyWith(
        status: VoiceCaptureStatus.result,
        liveText: _liveText,
        resultText: text,
        level: 0,
        pauseProgress: 0,
      ),
    );
  }

  void _resetSession() {
    _stopTicker();
    _segments.clear();
    _partial = '';
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(_tickInterval, (_) => tick());
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  @override
  Future<void> close() async {
    _stopTicker();
    await _sub.cancel();
    if (state.isRecording || state.status == VoiceCaptureStatus.finishing) {
      await _speech.cancel();
    }
    return super.close();
  }
}

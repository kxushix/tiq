import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/logging/log.dart';
import '../../../../core/speech/endpointer.dart';
import '../../../../core/speech/voice_gate.dart';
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

  /// Separates the user's voice from background sound. New per session.
  VoiceGate _gate = VoiceGate();
  int _levelSamples = 0;

  DateTime _lastActivity = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _sessionStart = DateTime.fromMillisecondsSinceEpoch(0);

  static const _area = 'Voice';

  /// Longest wait for the recogniser to say it is listening. The native
  /// side has its own 3 s watchdog and fallback; this is the last guard.
  static const startTimeout = Duration(seconds: 10);
  Timer? _startGuard;

  String get _elapsed {
    final ms = _now().difference(_sessionStart).inMilliseconds;
    return '${(ms / 1000).toStringAsFixed(1)}s';
  }

  Timer? _ticker;

  /// Mic button: starts when idle, stops when recording.
  Future<void> toggle() async {
    if (state.isRecording) return stop();
    if (state.status == VoiceCaptureStatus.finishing) return;
    return start();
  }

  Future<void> start() async {
    _resetSession();
    _sessionStart = _now();
    Log.i(_area, 'Capture started');
    emit(const VoiceCaptureState(status: VoiceCaptureStatus.preparing));

    var permission = await _speech.checkPermission();
    if (permission == SpeechPermission.notDetermined ||
        permission == SpeechPermission.denied) {
      Log.i(_area, 'Asking for microphone permission (was ${permission.name})');
      permission = await _speech.requestPermission();
    }
    if (isClosed) return;
    if (permission != SpeechPermission.granted) {
      Log.w(_area, 'Permission not granted: ${permission.name}');
      emit(
        VoiceCaptureState(
          status: VoiceCaptureStatus.permissionDenied,
          permission: permission,
        ),
      );
      return;
    }
    // The user may have cancelled while the prompt was open.
    if (state.status != VoiceCaptureStatus.preparing) {
      Log.d(_area, 'Cancelled while asking for permission');
      return;
    }
    _startGuard?.cancel();
    _startGuard = Timer(startTimeout, _onStartTimeout);
    try {
      await _speech.start();
    } catch (e) {
      _startGuard?.cancel();
      if (isClosed) return;
      emit(
        state.copyWith(
          status: VoiceCaptureStatus.error,
          errorCode: SpeechErrorCode.notAvailable,
        ),
      );
    }
  }

  void _onStartTimeout() {
    if (isClosed || state.status != VoiceCaptureStatus.preparing) return;
    Log.e(_area, 'Recogniser did not start within ${startTimeout.inSeconds}s');
    _speech.cancel();
    emit(
      state.copyWith(
        status: VoiceCaptureStatus.error,
        errorCode: SpeechErrorCode.notAvailable,
      ),
    );
  }

  Future<void> stop() async {
    if (state.status == VoiceCaptureStatus.preparing) {
      await cancel();
      return;
    }
    if (state.status != VoiceCaptureStatus.listening) return;
    Log.i(_area, 'Stopping after $_elapsed, waiting for final text');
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
    Log.d(_area, 'Cancelled');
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
    if (!active) {
      if (event is! SpeechLevel) {
        Log.d(_area, 'Ignored late ${event.runtimeType}');
      }
      return; // Late events from a cancelled session.
    }

    switch (event) {
      case SpeechStarted(:final onDevice):
        _startGuard?.cancel();
        Log.s(
          _area,
          'Listening (${onDevice ? 'on device' : 'system recogniser, may use network'})',
        );
        _lastActivity = _now();
        _startTicker();
        emit(
          s.copyWith(status: VoiceCaptureStatus.listening, onDevice: onDevice),
        );
      case SpeechLevel(:final level):
        if (s.status != VoiceCaptureStatus.listening) return;
        // Only the user's own voice holds the session open: background
        // sound (traffic, other people) does not reset the pause timer.
        final voice = _gate.onLevel(level, _now());
        if (voice) _lastActivity = _now();
        // About once a second: the numbers to tune the gate with.
        if (++_levelSamples % 20 == 0) {
          Log.d(
            _area,
            'mic ${level.toStringAsFixed(2)} · floor ${_gate.noiseFloor.toStringAsFixed(2)} · '
            'peak ${_gate.peak.toStringAsFixed(2)} · ${voice ? 'YOU' : 'background'}',
          );
        }
        final noisy = _gate.isNoisy;
        if (noisy != s.noisy) {
          (noisy ? Log.w : Log.i)(
            _area,
            noisy
                ? 'Noisy place (floor ${_gate.noiseFloor.toStringAsFixed(2)}): only near voice counts'
                : 'Background is quiet again',
          );
        }
        emit(s.copyWith(level: level, noisy: noisy));
      case SpeechPartial(:final text):
        _partial = text;
        if (_gate.textIsUsers(_now())) {
          Log.d(_area, 'partial: "$text"');
          _lastActivity = _now();
          emit(s.copyWith(liveText: _liveText, pauseProgress: 0));
        } else {
          // Shown, but does not keep the session open.
          Log.d(_area, 'partial without near voice (background?): "$text"');
          emit(s.copyWith(liveText: _liveText));
        }
      case SpeechSegment(:final text):
        if (_isBackground()) {
          Log.w(_area, 'Dropped segment heard without your voice: "$text"');
          _partial = '';
          _gate.startSegment();
          emit(s.copyWith(liveText: _liveText));
          return;
        }
        Log.i(_area, 'Segment ${_segments.length + 1} after pause: "$text"');
        _segments.add(text);
        _partial = '';
        _gate.startSegment();
        if (_gate.textIsUsers(_now())) _lastActivity = _now();
        emit(s.copyWith(liveText: _liveText, pauseProgress: 0));
      case SpeechFinal(:final text, :final confidence):
        Log.d(
          _area,
          'final: "$text"${confidence == null ? '' : ' (confidence ${confidence.toStringAsFixed(2)})'}',
        );
        if (text.trim().isNotEmpty && _isBackground()) {
          Log.w(_area, 'Dropped last words heard without your voice: "$text"');
          _partial = '';
        } else {
          _partial = text;
        }
        _finish();
      case SpeechFailure(:final code, :final message):
        final soft =
            code == SpeechErrorCode.noMatch ||
            code == SpeechErrorCode.speechTimeout;
        (soft ? Log.w : Log.e)(
          _area,
          'Recognition failed after $_elapsed: ${code.name} ($message)',
        );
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
        Log.d(_area, 'Session ended without a final result');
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
      Log.i(
        _area,
        'Auto-stop: ${silence.inMilliseconds} ms silence '
        '(needed ${needed.inMilliseconds} ms for '
        '${_liveText.trim().isEmpty
            ? 'no speech'
            : SentenceShape.looksIncomplete(_liveText)
            ? 'an unfinished sentence'
            : 'a finished sentence'})',
      );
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
      Log.w(_area, 'Nothing recognised after $_elapsed');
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
    if (_segments.isNotEmpty) {
      Log.d(
        _area,
        'Joined ${_segments.length + (_partial.isEmpty ? 0 : 1)} segments: "$_liveText"',
      );
    }
    Log.s(_area, 'Heard in $_elapsed: "$text"');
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

  /// A segment with no near voice at all, after the user already spoke,
  /// is someone else talking. The first segment is always kept: a quiet
  /// user is better than an empty result.
  bool _isBackground() => _segments.isNotEmpty && !_gate.voiceInSegment;

  void _resetSession() {
    _gate = VoiceGate();
    _levelSamples = 0;
    _startGuard?.cancel();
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
    _startGuard?.cancel();
    _stopTicker();
    await _sub.cancel();
    if (state.isRecording || state.status == VoiceCaptureStatus.finishing) {
      await _speech.cancel();
    }
    return super.close();
  }
}

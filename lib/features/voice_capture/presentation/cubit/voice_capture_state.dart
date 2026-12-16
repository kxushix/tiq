import '../../../../core/speech/speech_service.dart';

enum VoiceCaptureStatus {
  /// Nothing happening; the mic button is ready.
  idle,

  /// Checking or asking for permission, or waiting for the mic to open.
  preparing,

  /// The mic is open and words stream in.
  listening,

  /// The user tapped stop; waiting for the final text.
  finishing,

  /// Final text is ready to edit and save.
  result,

  /// Permission is missing; [VoiceCaptureState.permission] says which way.
  permissionDenied,
  error,
}

class VoiceCaptureState {
  const VoiceCaptureState({
    this.status = VoiceCaptureStatus.idle,
    this.liveText = '',
    this.resultText = '',
    this.level = 0,
    this.pauseProgress = 0,
    this.onDevice = false,
    this.noisy = false,
    this.errorCode,
    this.permission,
  });

  final VoiceCaptureStatus status;

  /// Words heard so far (partial results).
  final String liveText;

  /// The final, formatted text.
  final String resultText;

  /// Microphone loudness, 0–1, for the animation.
  final double level;

  /// How far the current pause is towards ending the session, 0–1.
  final double pauseProgress;

  /// The user stopped talking a moment ago; we are still listening.
  bool get isPausing =>
      status == VoiceCaptureStatus.listening && pauseProgress >= 0.35;

  /// True when recognition runs fully on the phone.
  final bool onDevice;

  /// Loud steady background sound; the sheet suggests holding the
  /// phone closer.
  final bool noisy;

  final SpeechErrorCode? errorCode;
  final SpeechPermission? permission;

  bool get isRecording =>
      status == VoiceCaptureStatus.listening ||
      status == VoiceCaptureStatus.preparing;

  VoiceCaptureState copyWith({
    VoiceCaptureStatus? status,
    String? liveText,
    String? resultText,
    double? level,
    double? pauseProgress,
    bool? onDevice,
    bool? noisy,
    SpeechErrorCode? errorCode,
    SpeechPermission? permission,
  }) {
    return VoiceCaptureState(
      status: status ?? this.status,
      liveText: liveText ?? this.liveText,
      resultText: resultText ?? this.resultText,
      level: level ?? this.level,
      pauseProgress: pauseProgress ?? this.pauseProgress,
      onDevice: onDevice ?? this.onDevice,
      noisy: noisy ?? this.noisy,
      errorCode: errorCode ?? this.errorCode,
      permission: permission ?? this.permission,
    );
  }
}

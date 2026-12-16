import 'package:tiq_speech/tiq_speech.dart';

export 'package:tiq_speech/tiq_speech.dart'
    show
        SpeechCapabilities,
        SpeechEnded,
        SpeechErrorCode,
        SpeechEvent,
        SpeechFailure,
        SpeechFinal,
        SpeechLevel,
        SpeechPartial,
        SpeechPermission,
        SpeechStarted;

/// What the app needs from speech recognition.
///
/// Features depend on this interface, not on the plugin, so they can be
/// tested with a fake and the engine can change later (for example to an
/// offline model) without touching the UI.
abstract interface class SpeechService {
  /// Session events, in order: started → level/partial… → final or
  /// failure → ended.
  Stream<SpeechEvent> get events;

  Future<SpeechCapabilities> capabilities();
  Future<SpeechPermission> checkPermission();
  Future<SpeechPermission> requestPermission();
  Future<void> openAppSettings();

  Future<void> start();
  Future<void> stop();
  Future<void> cancel();
}

/// [SpeechService] backed by the OS recogniser (Android / iOS).
class NativeSpeechService implements SpeechService {
  NativeSpeechService({TiqSpeech? speech, this.localeId})
    : _speech = speech ?? TiqSpeech();

  final TiqSpeech _speech;

  /// BCP-47 tag such as "en-IN". Null uses the phone's language.
  final String? localeId;

  @override
  Stream<SpeechEvent> get events => _speech.events;

  @override
  Future<SpeechCapabilities> capabilities() =>
      _speech.capabilities(localeId: localeId);

  @override
  Future<SpeechPermission> checkPermission() => _speech.checkPermission();

  @override
  Future<SpeechPermission> requestPermission() => _speech.requestPermission();

  @override
  Future<void> openAppSettings() => _speech.openAppSettings();

  @override
  Future<void> start() => _speech.start(ListenOptions(localeId: localeId));

  @override
  Future<void> stop() => _speech.stop();

  @override
  Future<void> cancel() => _speech.cancel();
}

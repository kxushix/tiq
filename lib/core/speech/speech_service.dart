import 'package:tiq_speech/tiq_speech.dart';

import '../logging/log.dart';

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
        SpeechSegment,
        SpeechStarted;

/// What the app needs from speech recognition.
///
/// Features depend on this interface, not on the plugin, so they can be
/// tested with a fake and the engine can change later (for example to an
/// offline model) without touching the UI.
abstract interface class SpeechService {
  /// Session events, in order: started → level/partial/segment… → final
  /// or failure → ended. Pauses produce segments; they do not end the
  /// session. The caller decides when to [stop].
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
  NativeSpeechService({
    TiqSpeech? speech,
    this.localeId = english,
    this.contextualPhrases = defaultPhrases,
    this.maxDuration = const Duration(seconds: 60),
  }) : _speech = speech ?? TiqSpeech();

  /// tiQ words the recogniser should prefer when it is unsure.
  static const defaultPhrases = [
    'tiQ',
    'remind me',
    'set an alarm',
    'rupees',
    'spent',
    'paid',
    'groceries',
    'rent',
    'salary',
    'gym',
    'meeting',
    'UPI',
    'EMI',
  ];

  final TiqSpeech _speech;

  /// tiQ understands English only, so it never uses the phone's language:
  /// a phone set to Hindi would otherwise get Hindi text back.
  static const english = 'en-IN';

  /// BCP-47 tag of the language to recognise. Always [english] in the app.
  final String localeId;

  /// Names and terms to bias recognition towards (later: contact names).
  final List<String> contextualPhrases;

  /// Hard limit for one session.
  final Duration maxDuration;

  @override
  Stream<SpeechEvent> get events => _speech.events;

  @override
  Future<SpeechCapabilities> capabilities() async {
    final c = await _speech.capabilities(localeId: localeId);
    Log.i(
      'Speech',
      'Capabilities: available=${c.available}, onDevice=${c.onDeviceAvailable}, locale=${c.localeId}',
    );
    return c;
  }

  @override
  Future<SpeechPermission> checkPermission() => _speech.checkPermission();

  @override
  Future<SpeechPermission> requestPermission() async {
    final p = await _speech.requestPermission();
    (p == SpeechPermission.granted ? Log.s : Log.w)(
      'Speech',
      'Permission answer: ${p.name}',
    );
    return p;
  }

  @override
  Future<void> openAppSettings() => _speech.openAppSettings();

  @override
  Future<void> start() async {
    Log.d(
      'Speech',
      'start(locale: $localeId, max: ${maxDuration.inSeconds}s, ${contextualPhrases.length} hint phrases)',
    );
    try {
      await _speech.start(
        ListenOptions(
          localeId: localeId,
          contextualPhrases: contextualPhrases,
          maxDurationMs: maxDuration.inMilliseconds,
        ),
      );
    } catch (e, st) {
      Log.e('Speech', 'Native start failed', e, st);
      rethrow;
    }
  }

  @override
  Future<void> stop() {
    Log.d('Speech', 'stop()');
    return _speech.stop();
  }

  @override
  Future<void> cancel() {
    Log.d('Speech', 'cancel()');
    return _speech.cancel();
  }
}

/// Native speech-to-text for tiQ.
///
/// Android: `android.speech.SpeechRecognizer` (on-device on Android 12+).
/// iOS: `SFSpeechRecognizer` (on-device where the language supports it).
library;

import 'package:flutter/foundation.dart';

import 'src/messages.g.dart';

export 'src/messages.g.dart'
    show
        ListenOptions,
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

class TiqSpeech {
  TiqSpeech({
    @visibleForTesting TiqSpeechHostApi? hostApi,
    @visibleForTesting this._eventStream,
  }) : _host = hostApi ?? TiqSpeechHostApi();

  final TiqSpeechHostApi _host;
  final Stream<SpeechEvent>? _eventStream;

  /// All session events. Listen before calling [start].
  ///
  /// Broadcast, and kept open when listeners come and go, so the native
  /// side always has a sink to send to.
  late final Stream<SpeechEvent> events =
      (_eventStream ?? speechEvents()).asBroadcastStream();

  Future<SpeechCapabilities> capabilities({String? localeId}) =>
      _host.getCapabilities(localeId);

  Future<SpeechPermission> checkPermission() => _host.checkPermission();

  /// Shows the system prompt(s) when the OS still allows it.
  Future<SpeechPermission> requestPermission() => _host.requestPermission();

  Future<void> openAppSettings() => _host.openAppSettings();

  Future<void> start([ListenOptions? options]) =>
      _host.startListening(options ?? ListenOptions());

  /// Stops recording; a [SpeechFinal] or [SpeechFailure] follows.
  Future<void> stop() => _host.stopListening();

  /// Stops recording and drops the result.
  Future<void> cancel() => _host.cancel();
}

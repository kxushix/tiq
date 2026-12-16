import 'package:pigeon/pigeon.dart';

// Interface between Dart and the native speech recognisers.
// After editing, regenerate with:
//   fvm dart run pigeon --input pigeon/messages.dart

@ConfigurePigeon(
  PigeonOptions(
    dartPackageName: 'tiq_speech',
    dartOut: 'lib/src/messages.g.dart',
    kotlinOut: 'android/src/main/kotlin/com/tiq/tiq_speech/Messages.g.kt',
    kotlinOptions: KotlinOptions(package: 'com.tiq.tiq_speech'),
    swiftOut: ['ios/tiq_speech/Sources/tiq_speech/Messages.g.swift'],
  ),
)
/// Combined microphone + speech-recognition permission state.
enum SpeechPermission {
  granted,
  denied,

  /// The user denied it and the OS will not show the prompt again:
  /// only the system Settings app can change it.
  permanentlyDenied,

  /// Blocked by device policy (iOS Screen Time, MDM, …).
  restricted,
  notDetermined,
}

enum SpeechErrorCode {
  permissionDenied,

  /// No speech recogniser on this device (or for this language).
  notAvailable,
  languageNotSupported,

  /// The user did not say anything we could recognise.
  noMatch,
  speechTimeout,
  network,
  audio,
  busy,
  unknown,
}

class SpeechCapabilities {
  SpeechCapabilities({
    required this.available,
    required this.onDeviceAvailable,
    required this.localeId,
  });

  /// A system speech recogniser exists and can be used now.
  bool available;

  /// Recognition can run fully offline on this device for [localeId].
  bool onDeviceAvailable;

  /// The locale the recogniser will use, e.g. "en-IN".
  String localeId;
}

class ListenOptions {
  ListenOptions({
    this.localeId,
    this.preferOnDevice = true,
    this.partialResults = true,
  });

  /// BCP-47 tag such as "en-IN". Null uses the device language.
  String? localeId;

  /// Use offline, on-device recognition when the OS supports it.
  bool preferOnDevice;

  /// Stream text while the user is still speaking.
  bool partialResults;
}

/// Everything the recogniser reports, in order, on one stream.
sealed class SpeechEvent {}

/// The microphone is open. [onDevice] tells whether audio stays on the phone.
class SpeechStarted extends SpeechEvent {
  SpeechStarted({required this.onDevice});
  bool onDevice;
}

/// Input loudness, normalised to 0–1. Arrives many times a second.
class SpeechLevel extends SpeechEvent {
  SpeechLevel({required this.level});
  double level;
}

/// Best guess so far; replaced by later partials and by the final result.
class SpeechPartial extends SpeechEvent {
  SpeechPartial({required this.text});
  String text;
}

class SpeechFinal extends SpeechEvent {
  SpeechFinal({required this.text, this.confidence});
  String text;

  /// 0–1 when the platform reports it.
  double? confidence;
}

class SpeechFailure extends SpeechEvent {
  SpeechFailure({required this.code, required this.message});
  SpeechErrorCode code;
  String message;
}

/// The session is over (after a final result, a failure or a cancel).
class SpeechEnded extends SpeechEvent {
  SpeechEnded();
}

@HostApi()
abstract class TiqSpeechHostApi {
  SpeechCapabilities getCapabilities(String? localeId);

  SpeechPermission checkPermission();

  @async
  SpeechPermission requestPermission();

  /// Opens this app's page in the system Settings app.
  void openAppSettings();

  /// Starts a session. Results arrive on [TiqSpeechEventApi.speechEvents].
  void startListening(ListenOptions options);

  /// Stops recording and asks for the final result.
  void stopListening();

  /// Stops recording and drops the result.
  void cancel();
}

@EventChannelApi()
abstract class TiqSpeechEventApi {
  SpeechEvent speechEvents();
}

import AVFoundation
import Flutter
import Speech
import UIKit

/// Speech-to-text with Apple's Speech framework (no bundled model).
///
/// Uses on-device recognition when the device supports it for the chosen
/// language, so audio does not leave the phone.
public class TiqSpeechPlugin: NSObject, FlutterPlugin, TiqSpeechHostApi {
  private let events = EventBridge()
  private var session: SpeechSession?

  public static func register(with registrar: FlutterPluginRegistrar) {
    let instance = TiqSpeechPlugin()
    TiqSpeechHostApiSetup.setUp(binaryMessenger: registrar.messenger(), api: instance)
    SpeechEventsStreamHandler.register(with: registrar.messenger(), streamHandler: instance.events)

    // Never keep the microphone open in the background.
    NotificationCenter.default.addObserver(
      instance,
      selector: #selector(appDidEnterBackground),
      name: UIApplication.didEnterBackgroundNotification,
      object: nil
    )
  }

  @objc private func appDidEnterBackground() {
    session?.cancel()
    session = nil
  }

  // MARK: - Host API

  func getCapabilities(localeId: String?) throws -> SpeechCapabilities {
    let recognizer = Self.makeRecognizer(localeId)
    return SpeechCapabilities(
      available: recognizer?.isAvailable ?? false,
      onDeviceAvailable: recognizer?.supportsOnDeviceRecognition ?? false,
      localeId: (recognizer?.locale ?? Locale.current).identifier
        .replacingOccurrences(of: "_", with: "-")
    )
  }

  func checkPermission() throws -> SpeechPermission {
    Self.currentPermission()
  }

  func requestPermission() async throws -> SpeechPermission {
    if SFSpeechRecognizer.authorizationStatus() == .notDetermined {
      _ = await withCheckedContinuation { (c: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in
        SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0) }
      }
    }
    if Self.micStatus() == .notDetermined {
      if #available(iOS 17.0, *) {
        _ = await AVAudioApplication.requestRecordPermission()
      } else {
        _ = await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
          AVAudioSession.sharedInstance().requestRecordPermission { c.resume(returning: $0) }
        }
      }
    }
    return Self.currentPermission()
  }

  func openAppSettings() throws {
    guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
    DispatchQueue.main.async { UIApplication.shared.open(url) }
  }

  func startListening(options: ListenOptions) throws {
    session?.cancel()
    session = nil

    guard Self.currentPermission() == .granted else {
      events.fail(.permissionDenied, "Microphone or speech recognition permission is not granted.")
      return
    }
    guard let recognizer = Self.makeRecognizer(options.localeId) else {
      events.fail(.languageNotSupported, "Speech recognition does not support this language.")
      return
    }
    guard recognizer.isAvailable else {
      events.fail(.notAvailable, "Speech recognition is not available right now.")
      return
    }

    let newSession = SpeechSession(
      recognizer: recognizer,
      options: options,
      emit: { [events] in events.emit($0) },
      onFinished: { [weak self] done in
        if self?.session === done { self?.session = nil }
      }
    )
    do {
      try newSession.start()
      session = newSession
    } catch {
      newSession.cancel(silently: true)
      events.fail(.audio, "Could not start the microphone: \(error.localizedDescription)")
    }
  }

  func stopListening() throws {
    session?.stop()
  }

  func cancel() throws {
    session?.cancel()
    session = nil
  }

  // MARK: - Helpers

  private enum MicStatus { case granted, denied, notDetermined }

  private static func micStatus() -> MicStatus {
    if #available(iOS 17.0, *) {
      switch AVAudioApplication.shared.recordPermission {
      case .granted: return .granted
      case .denied: return .denied
      default: return .notDetermined
      }
    }
    switch AVAudioSession.sharedInstance().recordPermission {
    case .granted: return .granted
    case .denied: return .denied
    default: return .notDetermined
    }
  }

  /// Combines the microphone and speech permissions. iOS never shows a
  /// prompt twice, so any "denied" can only be undone in Settings.
  private static func currentPermission() -> SpeechPermission {
    let speech = SFSpeechRecognizer.authorizationStatus()
    let mic = micStatus()
    if speech == .restricted { return .restricted }
    if speech == .denied || mic == .denied { return .permanentlyDenied }
    if speech == .authorized && mic == .granted { return .granted }
    return .notDetermined
  }

  private static func makeRecognizer(_ localeId: String?) -> SFSpeechRecognizer? {
    if let id = localeId?.trimmingCharacters(in: .whitespaces), !id.isEmpty,
       let recognizer = SFSpeechRecognizer(locale: Locale(identifier: id)) {
      return recognizer
    }
    return SFSpeechRecognizer()
  }
}

/// Holds the Dart-side event sink and always emits on the main thread.
final class EventBridge: SpeechEventsStreamHandler {
  private var sink: PigeonEventSink<SpeechEvent>?

  override func onListen(withArguments arguments: Any?, sink: PigeonEventSink<SpeechEvent>) {
    self.sink = sink
  }

  override func onCancel(withArguments arguments: Any?) {
    sink = nil
  }

  func emit(_ event: SpeechEvent) {
    if Thread.isMainThread {
      sink?.success(event)
    } else {
      DispatchQueue.main.async { [weak self] in self?.sink?.success(event) }
    }
  }

  func fail(_ code: SpeechErrorCode, _ message: String) {
    emit(SpeechFailure(code: code, message: message))
    emit(SpeechEnded())
  }
}

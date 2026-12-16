import AVFoundation
import Speech

/// One tap-to-talk session: AVAudioEngine microphone → SFSpeechRecognizer.
///
/// Emits, in order: SpeechStarted, SpeechLevel/SpeechPartial (many),
/// then exactly one of SpeechFinal or SpeechFailure, then SpeechEnded.
///
/// iOS does not stop on silence by itself, so this class does: it stops
/// after a pause once the user has spoken, or if nothing is said at all.
final class SpeechSession {
  private enum Timing {
    static let silenceAfterSpeech: TimeInterval = 2.0
    static let silenceBeforeSpeech: TimeInterval = 6.0
    static let maxDuration: TimeInterval = 60.0
    static let stopTimeout: TimeInterval = 3.0
    static let levelInterval: CFTimeInterval = 0.05
  }

  private enum SessionError: LocalizedError {
    case noAudioInput
    var errorDescription: String? { "No audio input is available." }
  }

  private let recognizer: SFSpeechRecognizer
  private let options: ListenOptions
  private let emit: (SpeechEvent) -> Void
  private let onFinished: (SpeechSession) -> Void

  private let engine = AVAudioEngine()
  private var request: SFSpeechAudioBufferRecognitionRequest?
  private var task: SFSpeechRecognitionTask?
  private var tapInstalled = false

  private var lastText = ""
  private var stopRequested = false
  private var finished = false
  private var silenceTimer: Timer?
  private var maxTimer: Timer?
  private var stopTimer: Timer?
  private var lastLevelAt: CFTimeInterval = 0  // audio thread only

  init(
    recognizer: SFSpeechRecognizer,
    options: ListenOptions,
    emit: @escaping (SpeechEvent) -> Void,
    onFinished: @escaping (SpeechSession) -> Void
  ) {
    self.recognizer = recognizer
    self.options = options
    self.emit = emit
    self.onFinished = onFinished
  }

  func start() throws {
    let audio = AVAudioSession.sharedInstance()
    try audio.setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers, .defaultToSpeaker])
    try audio.setActive(true, options: .notifyOthersOnDeactivation)

    let request = SFSpeechAudioBufferRecognitionRequest()
    request.shouldReportPartialResults = options.partialResults
    request.taskHint = .dictation
    let onDevice = options.preferOnDevice && recognizer.supportsOnDeviceRecognition
    request.requiresOnDeviceRecognition = onDevice
    if #available(iOS 16.0, *) {
      request.addsPunctuation = true
    }
    self.request = request

    let input = engine.inputNode
    let format = input.outputFormat(forBus: 0)
    guard format.sampleRate > 0, format.channelCount > 0 else { throw SessionError.noAudioInput }
    input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
      request.append(buffer)
      self?.reportLevel(buffer)
    }
    tapInstalled = true
    engine.prepare()
    try engine.start()

    task = recognizer.recognitionTask(with: request) { [weak self] result, error in
      DispatchQueue.main.async { self?.handle(result: result, error: error) }
    }

    NotificationCenter.default.addObserver(
      self,
      selector: #selector(audioInterrupted),
      name: AVAudioSession.interruptionNotification,
      object: audio
    )

    emit(SpeechStarted(onDevice: onDevice))
    maxTimer = Timer.scheduledTimer(withTimeInterval: Timing.maxDuration, repeats: false) { [weak self] _ in
      self?.stop()
    }
    armSilenceTimer(Timing.silenceBeforeSpeech)
  }

  /// Ends recording; the final result follows.
  func stop() {
    guard !finished, !stopRequested else { return }
    stopRequested = true
    invalidateTimers()
    stopAudio()
    request?.endAudio()
    stopTimer = Timer.scheduledTimer(withTimeInterval: Timing.stopTimeout, repeats: false) { [weak self] _ in
      self?.finishWithLastTextOr(.noMatch)
    }
  }

  /// Ends recording and drops the result.
  func cancel(silently: Bool = false) {
    guard !finished else { return }
    task?.cancel()
    finish(emitEnded: !silently)
  }

  // MARK: - Recognition results

  private func handle(result: SFSpeechRecognitionResult?, error: Error?) {
    guard !finished else { return }

    if let result {
      let text = result.bestTranscription.formattedString
      if !text.isEmpty, text != lastText {
        lastText = text
        if !result.isFinal {
          emit(SpeechPartial(text: text))
          if !stopRequested { armSilenceTimer(Timing.silenceAfterSpeech) }
        }
      }
      if result.isFinal {
        let segments = result.bestTranscription.segments
        let confidence = segments.isEmpty
          ? nil
          : Double(segments.map(\.confidence).reduce(0, +)) / Double(segments.count)
        if lastText.isEmpty {
          emit(SpeechFailure(code: .noMatch, message: "No speech was recognised."))
        } else {
          emit(SpeechFinal(text: lastText, confidence: (confidence ?? 0) > 0 ? confidence : nil))
        }
        finish()
        return
      }
    }

    if let error {
      if !lastText.isEmpty {
        // The words already arrived; an error after them (often "no speech"
        // or "cancelled" after a stop) must not lose them.
        emit(SpeechFinal(text: lastText, confidence: nil))
      } else {
        emit(SpeechFailure(code: Self.map(error), message: error.localizedDescription))
      }
      finish()
    }
  }

  private func finishWithLastTextOr(_ code: SpeechErrorCode) {
    guard !finished else { return }
    if lastText.isEmpty {
      emit(SpeechFailure(code: code, message: "No speech was recognised."))
    } else {
      emit(SpeechFinal(text: lastText, confidence: nil))
    }
    task?.cancel()
    finish()
  }

  // MARK: - Timers, audio, cleanup

  private func armSilenceTimer(_ interval: TimeInterval) {
    silenceTimer?.invalidate()
    silenceTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
      self?.stop()
    }
  }

  @objc private func audioInterrupted(_ note: Notification) {
    // A phone call or Siri took the microphone: keep what we have.
    DispatchQueue.main.async { [weak self] in self?.stop() }
  }

  /// Runs on the audio thread.
  private func reportLevel(_ buffer: AVAudioPCMBuffer) {
    let now = CACurrentMediaTime()
    guard now - lastLevelAt >= Timing.levelInterval,
          let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return }
    lastLevelAt = now
    let count = Int(buffer.frameLength)
    var sum: Float = 0
    for i in 0..<count { sum += samples[i] * samples[i] }
    let rms = sqrt(sum / Float(count))
    let db = 20 * log10(max(rms, 1e-7))
    // About -50 dB (quiet room) … -5 dB (loud speech) → 0 … 1.
    let level = Double(min(max((db + 50) / 45, 0), 1))
    emit(SpeechLevel(level: level))
  }

  private func invalidateTimers() {
    silenceTimer?.invalidate()
    maxTimer?.invalidate()
    silenceTimer = nil
    maxTimer = nil
  }

  private func stopAudio() {
    if engine.isRunning { engine.stop() }
    if tapInstalled {
      engine.inputNode.removeTap(onBus: 0)
      tapInstalled = false
    }
  }

  private func finish(emitEnded: Bool = true) {
    guard !finished else { return }
    finished = true
    invalidateTimers()
    stopTimer?.invalidate()
    stopTimer = nil
    stopAudio()
    NotificationCenter.default.removeObserver(self)
    task = nil
    request = nil
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    if emitEnded { emit(SpeechEnded()) }
    onFinished(self)
  }

  private static func map(_ error: Error) -> SpeechErrorCode {
    let e = error as NSError
    switch (e.domain, e.code) {
    case ("kAFAssistantErrorDomain", 1110), ("kAFAssistantErrorDomain", 203):
      return .noMatch
    case ("kAFAssistantErrorDomain", 1700), ("kAFAssistantErrorDomain", 1107):
      return .busy
    case ("kLSRErrorDomain", 102):
      return .languageNotSupported
    case ("kLSRErrorDomain", 201):
      return .notAvailable
    case (NSURLErrorDomain, _):
      return .network
    default:
      return .unknown
    }
  }
}

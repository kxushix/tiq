import AVFoundation
import Speech

/// One tap-to-talk session: AVAudioEngine microphone → SFSpeechRecognizer,
/// that survives pauses.
///
/// The microphone stays open until [stop], [cancel] or the max duration.
/// The Dart side decides when the user is done (pause length depends on
/// whether the sentence sounds finished).
///
/// Two iOS behaviours are handled here:
/// * after a long pause the recogniser may restart its transcript from
///   empty: the earlier text is sent as a SpeechSegment first;
/// * the recogniser may end a task on its own: the text is sent as a
///   SpeechSegment and a new task continues on the same microphone.
///
/// Emits, in order: SpeechStarted, SpeechLevel/SpeechPartial/SpeechSegment
/// (many), then exactly one of SpeechFinal or SpeechFailure, then SpeechEnded.
final class SpeechSession {
  private enum Timing {
    static let defaultMaxDuration: TimeInterval = 60.0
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
  private var task: SFSpeechRecognitionTask?
  private var tapInstalled = false
  private var onDevice = false

  /// The request the audio tap feeds. Swapped when a task is restarted,
  /// read on the audio thread, so guarded by a lock.
  private let requestLock = NSLock()
  private var _request: SFSpeechAudioBufferRecognitionRequest?
  private var request: SFSpeechAudioBufferRecognitionRequest? {
    get { requestLock.lock(); defer { requestLock.unlock() }; return _request }
    set { requestLock.lock(); _request = newValue; requestLock.unlock() }
  }

  /// Text of the current segment.
  private var lastText = ""
  private var hadSegments = false
  private var stopRequested = false
  private var finished = false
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

    onDevice = options.preferOnDevice && recognizer.supportsOnDeviceRecognition

    let input = engine.inputNode
    // Apple's voice processing: noise suppression and automatic gain, the
    // same path FaceTime uses. Must be set before the format is read.
    // Not fatal if a device or route does not support it.
    do {
      try input.setVoiceProcessingEnabled(true)
    } catch {
      NSLog("[tiQ] Voice processing unavailable: \(error.localizedDescription)")
    }
    let format = input.outputFormat(forBus: 0)
    guard format.sampleRate > 0, format.channelCount > 0 else { throw SessionError.noAudioInput }
    input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
      guard let self else { return }
      self.request?.append(buffer)
      self.reportLevel(buffer)
    }
    tapInstalled = true
    engine.prepare()
    try engine.start()
    startTask()

    NotificationCenter.default.addObserver(
      self,
      selector: #selector(audioInterrupted),
      name: AVAudioSession.interruptionNotification,
      object: audio
    )

    emit(SpeechStarted(onDevice: onDevice))
    let max = options.maxDurationMs.map { TimeInterval($0) / 1000 } ?? Timing.defaultMaxDuration
    maxTimer = Timer.scheduledTimer(withTimeInterval: max, repeats: false) { [weak self] _ in
      self?.stop()
    }
  }

  /// Ends recording; the final result follows.
  func stop() {
    guard !finished, !stopRequested else { return }
    stopRequested = true
    maxTimer?.invalidate()
    stopAudio()
    request?.endAudio()
    stopTimer = Timer.scheduledTimer(withTimeInterval: Timing.stopTimeout, repeats: false) { [weak self] _ in
      self?.finishAfterStop()
    }
  }

  /// Ends recording and drops the result.
  func cancel(silently: Bool = false) {
    guard !finished else { return }
    task?.cancel()
    finish(emitEnded: !silently)
  }

  // MARK: - Recognition tasks

  private func startTask() {
    let newRequest = SFSpeechAudioBufferRecognitionRequest()
    newRequest.shouldReportPartialResults = options.partialResults
    newRequest.taskHint = .dictation
    newRequest.requiresOnDeviceRecognition = onDevice
    if #available(iOS 16.0, *) {
      newRequest.addsPunctuation = true
    }
    if let phrases = options.contextualPhrases, !phrases.isEmpty {
      newRequest.contextualStrings = phrases
    }
    request = newRequest
    task = recognizer.recognitionTask(with: newRequest) { [weak self, weak newRequest] result, error in
      DispatchQueue.main.async {
        // Ignore callbacks from a task that was already replaced.
        guard let self, let newRequest, self.request === newRequest else { return }
        self.handle(result: result, error: error)
      }
    }
  }

  /// Sends the current text as a segment and continues with a new task.
  private func commitAndContinue() {
    commitSegment()
    let old = request
    task?.finish()
    request = nil
    old?.endAudio()
    startTask()
  }

  private func commitSegment() {
    if !lastText.isEmpty {
      emit(SpeechSegment(text: lastText))
      hadSegments = true
    }
    lastText = ""
  }

  private func handle(result: SFSpeechRecognitionResult?, error: Error?) {
    guard !finished else { return }

    if let result {
      let text = result.bestTranscription.formattedString
      if !text.isEmpty, text != lastText {
        if Self.isRestart(old: lastText, new: text) {
          // iOS dropped the earlier words from the transcript after a pause.
          commitSegment()
        }
        lastText = text
        if !result.isFinal { emit(SpeechPartial(text: text)) }
      }
      if result.isFinal {
        if stopRequested {
          let segments = result.bestTranscription.segments
          let avg = segments.isEmpty
            ? 0
            : Double(segments.map(\.confidence).reduce(0, +)) / Double(segments.count)
          finishAfterStop(confidence: avg > 0 ? avg : nil)
        } else {
          commitAndContinue()
        }
        return
      }
    }

    if let error {
      if stopRequested {
        finishAfterStop()
      } else if Self.map(error) == .noMatch, hadSegments || !lastText.isEmpty {
        // A quiet stretch ended the task; keep listening.
        commitAndContinue()
      } else if hadSegments || !lastText.isEmpty {
        // Do not throw away words already heard.
        stopRequested = true
        stopAudio()
        finishAfterStop()
      } else {
        emit(SpeechFailure(code: Self.map(error), message: error.localizedDescription))
        finish()
      }
    }
  }

  /// True when [new] is a fresh transcript, not a revision of [old].
  static func isRestart(old: String, new: String) -> Bool {
    guard !old.isEmpty, new.count < old.count else { return false }
    let o = old.lowercased()
    let n = new.lowercased()
    if o.hasPrefix(n) { return false }
    let firstWord: (String) -> Substring = { $0.split(separator: " ").first ?? "" }
    return firstWord(o) != firstWord(n) || n.count < o.count / 2
  }

  /// Final = the last (possibly empty) segment; earlier ones were sent.
  private func finishAfterStop(confidence: Double? = nil) {
    guard !finished else { return }
    if lastText.isEmpty && !hadSegments {
      emit(SpeechFailure(code: .noMatch, message: "No speech was recognised."))
    } else {
      emit(SpeechFinal(text: lastText, confidence: confidence))
    }
    task?.cancel()
    finish()
  }

  // MARK: - Audio and cleanup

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
    maxTimer?.invalidate()
    stopTimer?.invalidate()
    maxTimer = nil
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

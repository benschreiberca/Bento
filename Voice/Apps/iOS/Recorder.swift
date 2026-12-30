import AVFoundation
import Foundation
import Speech
import UIKit

// Only the containing app links the microphone. The audio tap is installed from
// a nonisolated context. No sample buffers are retained or written to disk.
private final class AudioTap: @unchecked Sendable {
  private let lock = NSLock()
  private var request: SFSpeechAudioBufferRecognitionRequest?
  func attach(
    _ input: AVAudioInputNode, format: AVAudioFormat, request: SFSpeechAudioBufferRecognitionRequest
  ) {
    lock.lock()
    self.request = request
    lock.unlock()
    input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
      guard let self else { return }
      self.lock.lock()
      self.request?.append(buffer)
      self.lock.unlock()
    }
  }
  func close() {
    lock.lock()
    request = nil
    lock.unlock()
  }
  static func authorized() async -> Bool {
    await withCheckedContinuation { continuation in
      SFSpeechRecognizer.requestAuthorization { status in
        continuation.resume(returning: status == .authorized)
      }
    }
  }
}

@MainActor final class Recorder {
  enum Purpose { case dictate, train, linked }
  weak var studio: Studio?
  private let tap = AudioTap()
  private var engine: AVAudioEngine?
  private var session = AVAudioSession.sharedInstance()
  private var task: SFSpeechRecognitionTask?
  private var recognizer: SFSpeechRecognizer?
  private var request: SFSpeechAudioBufferRecognitionRequest?
  private var timer: Timer?
  private var id: UUID?
  private var deadline = Date()
  private var stopping = false
  private var purpose: Purpose = .dictate
  var busy: Bool { id != nil }
  var linked: Bool { busy && purpose == .linked }
  private func error(_ message: String) -> NSError {
    NSError(domain: "BentoVoice", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
  }
  func toggle(_ mode: Purpose) {
    if busy {
      stop()
      return
    }
    let token = UUID()
    id = token
    purpose = mode
    studio?.notice = ""
    studio?.preview = ""
    studio?.voiceLabel = "Starting"
    studio?.working = true
    studio?.trainingAudio = mode == .train
    Task { await begin(token) }
  }
  private func begin(_ token: UUID) async {
    guard let studio else { return }
    do {
      guard await AVAudioApplication.requestRecordPermission() else {
        throw error("Allow microphone access in Settings to dictate.")
      }
      guard id == token else { return }
      guard await AudioTap.authorized() else {
        throw error("Allow Speech Recognition in Settings to dictate.")
      }
      for _ in 0..<20 where UIApplication.shared.applicationState == .inactive && id == token {
        try await Task.sleep(for: .milliseconds(50))
      }
      guard id == token, UIApplication.shared.applicationState == .active else {
        if id == token { cancel("Bring BentoVoice to the foreground and try again.") }
        return
      }
      guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: studio.locale)),
        recognizer.supportsOnDeviceRecognition
      else {
        throw error(
          "Local English speech is unavailable. Try the other English region in the menu.")
      }
      self.recognizer = recognizer
      let request = SFSpeechAudioBufferRecognitionRequest()
      request.requiresOnDeviceRecognition = true
      request.shouldReportPartialResults = true
      request.addsPunctuation = true
      if purpose != .train { request.contextualStrings = Array(studio.words.prefix(60)) }
      self.request = request
      try session.setCategory(.record, mode: .measurement)
      try session.setActive(true)
      let engine = AVAudioEngine()
      let input = engine.inputNode
      let format = input.outputFormat(forBus: 0)
      guard format.channelCount > 0, format.sampleRate > 0 else {
        throw error("No microphone input. Reconnect your audio device.")
      }
      tap.attach(input, format: format, request: request)
      self.engine = engine
      task = recognizer.recognitionTask(with: request) { [weak self] result, failure in
        let text = result?.bestTranscription.formattedString
        let final = result?.isFinal == true
        let message = failure?.localizedDescription
        DispatchQueue.main.async {
          guard let self, self.id == token else { return }
          if let text { self.studio?.preview = text }
          if final, let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            self.complete(text)
          } else if let message {
            self.cancel(message)
          } else if final {
            self.cancel("No speech detected.")
          }
        }
      }
      engine.prepare()
      try engine.start()
      if linked {
        VoiceLink.clear()
        try VoiceLink.publish(token)
      }
      studio.recording = true
      studio.voiceLabel = "Stop"
      deadline = Date().addingTimeInterval(45)
      timer = Timer.scheduledTimer(withTimeInterval: 0.20, repeats: true) { [weak self] _ in
        Task { @MainActor in self?.tick(token) }
      }
    } catch { if id == token { cancel(error.localizedDescription) } }
  }
  private func tick(_ token: UUID) {
    guard token == id else { return }
    if stopping {
      if Date() >= deadline { cancel("Recognition took too long. Your previous item was kept.") }
    } else if engine?.isRunning != true {
      cancel("Recording interrupted.")
    } else if Date() >= deadline || (linked && VoiceLink.shouldStop(token)) {
      stop()
    }
  }
  private func releaseMic() {
    tap.close()
    if let engine {
      engine.stop()
      engine.inputNode.removeTap(onBus: 0)
      self.engine = nil
    }
    try? session.setActive(false, options: .notifyOthersOnDeactivation)
  }
  func stop() {
    guard !stopping else { return }
    guard let request, engine != nil else {
      cancel()
      return
    }
    stopping = true
    deadline = Date().addingTimeInterval(9)
    studio?.voiceLabel = "Finishing"
    studio?.recording = false
    releaseMic()
    request.endAudio()
  }
  func cancel(_ reason: String = "") {
    guard busy else { return }
    if linked { VoiceLink.clear() }
    reset()
    studio?.notice = reason
  }
  private func reset() {
    id = nil
    timer?.invalidate()
    timer = nil
    releaseMic()
    task?.cancel()
    task = nil
    request = nil
    recognizer = nil
    stopping = false
    studio?.recording = false
    studio?.working = false
    studio?.trainingAudio = false
    studio?.voiceLabel = "Dictate"
    studio?.preview = ""
  }
  private func complete(_ text: String) {
    guard let token = id, let studio else { return }
    let mode = purpose
    reset()
    if mode == .train {
      studio.instruction = text
      return
    }
    guard studio.saveDictation(text) else {
      if mode == .linked { VoiceLink.clear() }
      return
    }
    guard let last = studio.local.last else { return }
    if mode == .linked {
      do {
        try VoiceLink.publish(token, result: last.text)
        studio.notice = "Ready to insert for 60 seconds."
        Task {
          try? await Task.sleep(for: .seconds(61))
          if VoiceLink.read()?.id == token { VoiceLink.clear() }
        }
      } catch {
        VoiceLink.clear()
        studio.notice = "Link unavailable. Copy the last dictation here."
      }
    } else {
      studio.commit(last.text)
    }
  }
}

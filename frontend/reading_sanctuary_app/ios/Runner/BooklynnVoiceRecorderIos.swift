import AVFoundation
import Flutter
import Speech
import UIKit

final class BooklynnVoiceRecorderIos {
  static let shared = BooklynnVoiceRecorderIos()

  private var channel: FlutterMethodChannel?
  private var session: RecordingSession?

  private final class RecordingSession {
    let fileURL: URL
    let engine = AVAudioEngine()
    let writeLock = NSLock()
    var fileHandle: FileHandle?
    var converter: AVAudioConverter?
    var targetFormat: AVAudioFormat?
    var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    var recognitionTask: SFSpeechRecognitionTask?
    var paused = false
    var active = true
    var audioBytes: UInt32 = 0
    var segments: [String] = []
    var partial = ""
    var speechNotice: String?

    init(fileURL: URL) {
      self.fileURL = fileURL
    }
  }

  private init() {}

  func register(with registry: FlutterPluginRegistry) {
    guard let registrar = registry.registrar(forPlugin: "BooklynnVoiceRecorderIos") else {
      return
    }
    let ch = FlutterMethodChannel(
      name: "booklynn/voice_recorder",
      binaryMessenger: registrar.messenger()
    )
    channel = ch
    ch.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any]
    switch call.method {
    case "start":
      start(result: result)
    case "pause":
      setPaused(true, result: result)
    case "resume":
      setPaused(false, result: result)
    case "stop":
      stop(result: result)
    case "shareTranscript":
      let text = (args?["text"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
      if text.isEmpty {
        result(FlutterError(code: "EMPTY_TRANSCRIPT", message: "There is no transcript to share.", details: nil))
        return
      }
      DispatchQueue.main.async {
        guard let presenter = BooklynnIosBridge.topViewController() else {
          result(FlutterError(code: "SHARE_UNAVAILABLE", message: "No screen available to share.", details: nil))
          return
        }
        let vc = UIActivityViewController(activityItems: [text], applicationActivities: nil)
        if let popover = vc.popoverPresentationController {
          popover.sourceView = presenter.view
          popover.sourceRect = CGRect(x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 0, height: 0)
          popover.permittedArrowDirections = []
        }
        presenter.present(vc, animated: true) {
          result(nil)
        }
      }
    case "discard":
      discard()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func start(result: @escaping FlutterResult) {
    if session != nil {
      result(FlutterError(code: "BUSY", message: "A recording is already active.", details: nil))
      return
    }

    let audioSession = AVAudioSession.sharedInstance()
    if audioSession.recordPermission == .undetermined {
      audioSession.requestRecordPermission { granted in
        DispatchQueue.main.async {
          if granted {
            self.start(result: result)
          } else {
            result(FlutterError(code: "MIC", message: "Allow microphone access in Settings to record.", details: nil))
          }
        }
      }
      return
    }
    guard audioSession.recordPermission == .granted else {
      result(FlutterError(code: "MIC", message: "Allow microphone access in Settings to record.", details: nil))
      return
    }

    do {
      try audioSession.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
      try audioSession.setActive(true)
    } catch {
      result(FlutterError(code: "MIC", message: error.localizedDescription, details: nil))
      return
    }

    let docsDir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
    let recordingsDir = docsDir.appendingPathComponent("voice-recordings", isDirectory: true)
    try? FileManager.default.createDirectory(at: recordingsDir, withIntermediateDirectories: true)
    let fileURL = recordingsDir.appendingPathComponent("\(UUID().uuidString).wav")
    FileManager.default.createFile(atPath: fileURL.path, contents: Data(count: 44))

    guard let handle = try? FileHandle(forWritingTo: fileURL) else {
      result(FlutterError(code: "MIC", message: "Could not create recording file.", details: nil))
      return
    }
    try? handle.seekToEnd()

    let currentSession = RecordingSession(fileURL: fileURL)
    currentSession.fileHandle = handle
    session = currentSession

    let inputNode = currentSession.engine.inputNode
    let inputFormat = inputNode.outputFormat(forBus: 0)
    guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0,
          let targetFormat = AVAudioFormat(
      commonFormat: .pcmFormatInt16,
      sampleRate: 16000,
      channels: 1,
      interleaved: true
    ) else {
      handle.closeFile()
      currentSession.fileHandle = nil
      session = nil
      try? FileManager.default.removeItem(at: fileURL)
      try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
      result(FlutterError(code: "MIC", message: "Audio format unavailable.", details: nil))
      return
    }
    currentSession.targetFormat = targetFormat
    currentSession.converter = AVAudioConverter(from: inputFormat, to: targetFormat)

    startSpeechRecognitionIfAuthorized(for: currentSession)

    inputNode.removeTap(onBus: 0)
    inputNode.installTap(onBus: 0, bufferSize: 2048, format: inputFormat) { [weak self, weak currentSession] buffer, _ in
      guard let self, let s = currentSession, s.active, !s.paused else { return }
      self.processAudioBuffer(buffer, session: s)
    }

    do {
      currentSession.engine.prepare()
      try currentSession.engine.start()
      result(nil)
    } catch {
      discard()
      result(FlutterError(code: "MIC", message: error.localizedDescription, details: nil))
    }
  }

  private func processAudioBuffer(_ buffer: AVAudioPCMBuffer, session s: RecordingSession) {
    s.recognitionRequest?.append(buffer)

    guard let converter = s.converter, let targetFormat = s.targetFormat else { return }
    let ratio = targetFormat.sampleRate / buffer.format.sampleRate
    let capacity = AVAudioFrameCount(max(1, Int((Double(buffer.frameLength) * ratio).rounded(.up))))
    guard let converted = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: capacity) else { return }

    var provided = false
    var error: NSError?
    converter.convert(to: converted, error: &error) { _, outStatus in
      if provided {
        outStatus.pointee = .noDataNow
        return nil
      }
      provided = true
      outStatus.pointee = .haveData
      return buffer
    }

    guard error == nil, converted.frameLength > 0, let channelData = converted.int16ChannelData else {
      return
    }
    let byteCount = Int(converted.frameLength) * 2
    let data = Data(bytes: channelData[0], count: byteCount)
    s.writeLock.lock()
    defer { s.writeLock.unlock() }
    guard s.active, !s.paused, let handle = s.fileHandle else { return }
    handle.write(data)
    s.audioBytes += UInt32(byteCount)
  }

  private func startSpeechRecognitionIfAuthorized(for s: RecordingSession) {
    let status = SFSpeechRecognizer.authorizationStatus()
    if status == .notDetermined {
      SFSpeechRecognizer.requestAuthorization { [weak self, weak s] newStatus in
        DispatchQueue.main.async {
          guard let self, let s, self.session === s, s.active else { return }
          if newStatus == .authorized {
            self.beginRecognitionTask(for: s)
          } else {
            s.speechNotice = "Speech recognition permission was denied. Audio will still be saved."
            self.publishTranscript(for: s)
          }
        }
      }
      return
    }
    guard status == .authorized else {
      s.speechNotice = "Speech recognition is unavailable. Audio will still be saved."
      publishTranscript(for: s)
      return
    }
    beginRecognitionTask(for: s)
  }

  private func beginRecognitionTask(for s: RecordingSession) {
    guard let recognizer = SFSpeechRecognizer(), recognizer.isAvailable else {
      s.speechNotice = "Speech recognition is unavailable. Audio will still be saved."
      publishTranscript(for: s)
      return
    }
    let request = SFSpeechAudioBufferRecognitionRequest()
    request.shouldReportPartialResults = true
    s.recognitionRequest = request
    s.recognitionTask = recognizer.recognitionTask(with: request) { [weak self, weak s] res, err in
      guard let self, let s, self.session === s else { return }
      if let res {
        s.partial = res.bestTranscription.formattedString.trimmingCharacters(in: .whitespacesAndNewlines)
        if res.isFinal && !s.partial.isEmpty {
          s.segments.append(s.partial)
          s.partial = ""
        }
        self.publishTranscript(for: s)
      } else if let err {
        if s.active && !s.paused {
          s.speechNotice = "Live transcription stopped (\(err.localizedDescription)). Audio continued recording."
          self.publishTranscript(for: s)
        }
      }
    }
  }

  private func setPaused(_ paused: Bool, result: @escaping FlutterResult) {
    guard let s = session, s.active else {
      result(FlutterError(code: "INACTIVE", message: "There is no active recording.", details: nil))
      return
    }
    s.paused = paused
    if paused {
      s.engine.pause()
      s.recognitionRequest?.endAudio()
      s.recognitionTask?.cancel()
      s.recognitionRequest = nil
      s.recognitionTask = nil
      if !s.partial.isEmpty {
        s.segments.append(s.partial)
        s.partial = ""
      }
    } else {
      do {
        try s.engine.start()
        startSpeechRecognitionIfAuthorized(for: s)
      } catch {
        result(FlutterError(code: "MIC", message: error.localizedDescription, details: nil))
        return
      }
    }
    result(nil)
  }

  private func stop(result: @escaping FlutterResult) {
    guard let s = session, s.active else {
      result(FlutterError(code: "INACTIVE", message: "There is no active recording.", details: nil))
      return
    }
    s.active = false
    s.engine.stop()
    s.engine.inputNode.removeTap(onBus: 0)
    s.recognitionRequest?.endAudio()
    s.recognitionTask?.finish()

    if !s.partial.isEmpty {
      s.segments.append(s.partial)
      s.partial = ""
    }

    s.writeLock.lock()
    s.active = false
    let recordedBytes = s.audioBytes
    if let handle = s.fileHandle {
      try? handle.seek(toOffset: 0)
      handle.write(Self.wavHeader(dataBytes: recordedBytes, sampleRate: 16000))
      handle.closeFile()
      s.fileHandle = nil
    }
    s.writeLock.unlock()
    session = nil
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)

    if recordedBytes == 0 {
      try? FileManager.default.removeItem(at: s.fileURL)
      result(FlutterError(code: "RECORDING", message: "The recording is empty.", details: nil))
      return
    }

    let text = s.segments.filter { !$0.isEmpty }.joined(separator: "\n")
    result([
      "path": s.fileURL.path,
      "text": text,
      "notice": s.speechNotice as Any,
    ])
  }

  private func discard() {
    guard let s = session else { return }
    session = nil
    s.writeLock.lock()
    s.active = false
    s.engine.stop()
    s.engine.inputNode.removeTap(onBus: 0)
    s.recognitionRequest?.endAudio()
    s.recognitionTask?.cancel()
    s.fileHandle?.closeFile()
    s.fileHandle = nil
    s.writeLock.unlock()
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    try? FileManager.default.removeItem(at: s.fileURL)
  }

  private func publishTranscript(for s: RecordingSession) {
    let combined = (s.segments + [s.partial]).filter { !$0.isEmpty }.joined(separator: "\n")
    DispatchQueue.main.async {
      self.channel?.invokeMethod("transcript", arguments: [
        "text": combined,
        "notice": s.speechNotice as Any,
      ])
    }
  }

  private static func wavHeader(dataBytes: UInt32, sampleRate: UInt32) -> Data {
    var header = Data()
    header.append(contentsOf: "RIFF".utf8)
    var chunkSize = (dataBytes + 36).littleEndian
    header.append(Data(bytes: &chunkSize, count: 4))
    header.append(contentsOf: "WAVEfmt ".utf8)
    var subchunk1Size = UInt32(16).littleEndian
    var audioFormat = UInt16(1).littleEndian
    var channels = UInt16(1).littleEndian
    var rate = sampleRate.littleEndian
    var byteRate = (sampleRate * 2).littleEndian
    var blockAlign = UInt16(2).littleEndian
    var bitsPerSample = UInt16(16).littleEndian
    header.append(Data(bytes: &subchunk1Size, count: 4))
    header.append(Data(bytes: &audioFormat, count: 2))
    header.append(Data(bytes: &channels, count: 2))
    header.append(Data(bytes: &rate, count: 4))
    header.append(Data(bytes: &byteRate, count: 4))
    header.append(Data(bytes: &blockAlign, count: 2))
    header.append(Data(bytes: &bitsPerSample, count: 2))
    header.append(contentsOf: "data".utf8)
    var subchunk2Size = dataBytes.littleEndian
    header.append(Data(bytes: &subchunk2Size, count: 4))
    return header
  }
}

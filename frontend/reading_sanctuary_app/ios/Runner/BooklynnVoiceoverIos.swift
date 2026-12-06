import AVFoundation
import Flutter

final class BooklynnVoiceoverIos: NSObject, AVSpeechSynthesizerDelegate {
  static let shared = BooklynnVoiceoverIos()

  private let synthesizer = AVSpeechSynthesizer()
  private let renderQueue = DispatchQueue(label: "com.booklynn.voiceover")
  private var pendingResult: FlutterResult?
  private var pendingFileURL: URL?
  private var pcmBuffer = Data()
  private var sampleRate: UInt32 = 24000
  private var canceled = false

  private override init() {
    super.init()
    synthesizer.delegate = self
  }

  func register(with registry: FlutterPluginRegistry) {
    guard let registrar = registry.registrar(forPlugin: "BooklynnVoiceoverIos") else {
      return
    }
    let channel = FlutterMethodChannel(
      name: "reading_sanctuary/voiceover",
      binaryMessenger: registrar.messenger()
    )
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any]
    switch call.method {
    case "cancel":
      canceled = true
      synthesizer.stopSpeaking(at: .immediate)
      finishPending(success: false, errorMessage: "Voiceover was canceled.")
      result(nil)
    case "voices":
      let currentLocale = Locale.current
      let voices = AVSpeechSynthesisVoice.speechVoices()
        .sorted { $0.language < $1.language }
        .map { voice -> [String: Any] in
          let parsed = Locale(identifier: voice.language)
          let langCode = parsed.languageCode ?? voice.language
          let regionCode = parsed.regionCode ?? ""
          return [
            "id": voice.identifier,
            "locale": voice.language,
            "language": currentLocale.localizedString(forLanguageCode: langCode) ?? voice.name,
            "accent": regionCode.isEmpty ? "" : (currentLocale.localizedString(forRegionCode: regionCode) ?? regionCode),
            "network": false,
          ]
        }
      result(voices)
    case "render":
      render(args: args, result: result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func render(args: [String: Any]?, result: @escaping FlutterResult) {
    if pendingResult != nil {
      result(FlutterError(code: "BUSY", message: "A block is rendering.", details: nil))
      return
    }
    let text = (args?["text"] as? String) ?? ""
    if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || text.count > 4000 {
      result(FlutterError(code: "TEXT", message: "Enter a shorter narration block.", details: nil))
      return
    }

    let utterance = AVSpeechUtterance(string: text)
    if let voiceId = args?["voice"] as? String, !voiceId.isEmpty {
      guard let selected = AVSpeechSynthesisVoice(identifier: voiceId) else {
        result(FlutterError(code: "VOICE", message: "This voice is unavailable. Choose another voice.", details: nil))
        return
      }
      utterance.voice = selected
    }

    let speed = Float((args?["speed"] as? NSNumber)?.doubleValue ?? 1.0)
    let pitch = Float((args?["pitch"] as? NSNumber)?.doubleValue ?? 1.0)
    utterance.rate = min(max(AVSpeechUtteranceDefaultSpeechRate * speed, AVSpeechUtteranceMinimumSpeechRate), AVSpeechUtteranceMaximumSpeechRate)
    utterance.pitchMultiplier = min(max(pitch, 0.5), 2.0)

    let outURL = FileManager.default.temporaryDirectory.appendingPathComponent("voiceover-\(UUID().uuidString).wav")
    pendingResult = result
    pendingFileURL = outURL
    pcmBuffer = Data()
    sampleRate = 24000
    canceled = false

    let targetFormat = AVAudioFormat(
      commonFormat: .pcmFormatInt16,
      sampleRate: 24000,
      channels: 1,
      interleaved: true
    )!

    synthesizer.write(utterance) { [weak self] buffer in
      guard let self else { return }
      guard let pcm = buffer as? AVAudioPCMBuffer else { return }
      self.renderQueue.async {
        guard !self.canceled else { return }
        if pcm.frameLength == 0 {
          DispatchQueue.main.async {
            self.finishPending(success: true, errorMessage: "This voice could not generate audio.")
          }
          return
        }
        guard let converter = AVAudioConverter(from: pcm.format, to: targetFormat) else { return }
        let ratio = targetFormat.sampleRate / pcm.format.sampleRate
        let cap = AVAudioFrameCount(max(1, Int((Double(pcm.frameLength) * ratio).rounded(.up))))
        guard let converted = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: cap) else { return }

        var consumed = false
        var convErr: NSError?
        converter.convert(to: converted, error: &convErr) { _, status in
          if consumed {
            status.pointee = .noDataNow
            return nil
          }
          consumed = true
          status.pointee = .haveData
          return pcm
        }
        if convErr == nil, converted.frameLength > 0, let ptr = converted.int16ChannelData {
          self.pcmBuffer.append(Data(bytes: ptr[0], count: Int(converted.frameLength) * 2))
        }
      }
    }
  }

  private func finishPending(success: Bool, errorMessage: String) {
    renderQueue.async { [weak self] in
      guard let self else { return }
      let audioData = self.pcmBuffer
      self.pcmBuffer = Data()
      DispatchQueue.main.async {
        guard let callback = self.pendingResult, let fileURL = self.pendingFileURL else { return }
        self.pendingResult = nil
        self.pendingFileURL = nil

        guard success, !audioData.isEmpty, audioData.count <= 20_000_000 else {
          try? FileManager.default.removeItem(at: fileURL)
          callback(FlutterError(code: "SPEECH", message: errorMessage, details: nil))
          return
        }

        var wav = Self.wavHeader(dataBytes: UInt32(audioData.count), sampleRate: self.sampleRate)
        wav.append(audioData)
        do {
          try wav.write(to: fileURL)
          callback(fileURL.path)
        } catch {
          callback(FlutterError(code: "FILE", message: error.localizedDescription, details: nil))
        }
      }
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

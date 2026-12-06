import AVFoundation
import Flutter
import MediaPlayer
import NaturalLanguage
import Speech
import UIKit
import Vision

final class BooklynnIosBridge: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
  static let shared = BooklynnIosBridge()

  private var pendingExternalFiles: [[String: Any]] = []
  private var launcherWidgetsChannel: FlutterMethodChannel?
  private var readerSpeechChannel: FlutterMethodChannel?

  private var originalBrightness: CGFloat?
  private var pendingImageResult: FlutterResult?
  private var pendingImageReturnBytes = false
  private var remoteCommandsConfigured = false
  private var speechMediaActive = false

  private let speechEngine = AVAudioEngine()
  private var dictationTask: SFSpeechRecognitionTask?
  private var dictationRequest: SFSpeechAudioBufferRecognitionRequest?
  private var pendingDictationResult: FlutterResult?

  private override init() {
    super.init()
  }

  func register(with registry: FlutterPluginRegistry) {
    guard let registrar = registry.registrar(forPlugin: "BooklynnIosBridge") else {
      return
    }
    let messenger = registrar.messenger()

    let platformChannel = FlutterMethodChannel(
      name: "reading_sanctuary/reader_platform",
      binaryMessenger: messenger
    )
    platformChannel.setMethodCallHandler { [weak self] call, result in
      self?.handleReaderPlatform(call, result: result)
    }

    let safChannel = FlutterMethodChannel(
      name: "reading_sanctuary/saf",
      binaryMessenger: messenger
    )
    safChannel.setMethodCallHandler { [weak self] call, result in
      self?.handleSaf(call, result: result)
    }

    let widgetsChannel = FlutterMethodChannel(
      name: "booklynn/launcher_widgets",
      binaryMessenger: messenger
    )
    launcherWidgetsChannel = widgetsChannel
    widgetsChannel.setMethodCallHandler { [weak self] call, result in
      self?.handleLauncherWidgets(call, result: result)
    }

    let speechChannel = FlutterMethodChannel(
      name: "reading_sanctuary/reader_speech",
      binaryMessenger: messenger
    )
    readerSpeechChannel = speechChannel
    speechChannel.setMethodCallHandler { [weak self] call, result in
      self?.handleReaderSpeech(call, result: result)
    }
  }

  // MARK: - External File Handling (Files / AirDrop / Open In)

  @discardableResult
  func enqueueExternalURL(_ url: URL) -> Bool {
    guard url.isFileURL else { return false }
    let ext = url.pathExtension.lowercased()
    guard ["pdf", "epub", "mp3", "m4a", "m4b", "docx", "txt"].contains(ext) else {
      return false
    }

    let accessing = url.startAccessingSecurityScopedResource()
    defer {
      if accessing { url.stopAccessingSecurityScopedResource() }
    }

    do {
      let inboxDir = FileManager.default.temporaryDirectory.appendingPathComponent("booklynn_inbox", isDirectory: true)
      try FileManager.default.createDirectory(at: inboxDir, withIntermediateDirectories: true)
      let safeName = url.lastPathComponent.isEmpty ? "book.\(ext)" : url.lastPathComponent
      let destURL = inboxDir.appendingPathComponent("\(UUID().uuidString)-\(safeName)")
      if FileManager.default.fileExists(atPath: destURL.path) {
        try FileManager.default.removeItem(at: destURL)
      }
      try FileManager.default.copyItem(at: url, to: destURL)
      let attrs = try FileManager.default.attributesOfItem(atPath: destURL.path)
      let size = (attrs[.size] as? NSNumber)?.int64Value ?? 0
      pendingExternalFiles.append([
        "path": destURL.path,
        "name": safeName,
        "extension": ext,
        "size": size,
      ])
      launcherWidgetsChannel?.invokeMethod("externalFileAvailable", arguments: nil)
      return true
    } catch {
      return false
    }
  }

  // MARK: - reading_sanctuary/reader_platform

  private func handleReaderPlatform(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any]
    switch call.method {
    case "setVolumeFlipEnabled":
      result(true)
    case "setImmersiveReader":
      result(true)
    case "setKeepScreenOn":
      let enabled = (args?["enabled"] as? Bool) ?? false
      DispatchQueue.main.async {
        UIApplication.shared.isIdleTimerDisabled = enabled
        result(true)
      }
    case "setScreenBrightness":
      let value = (args?["brightness"] as? NSNumber)?.doubleValue ?? -1.0
      DispatchQueue.main.async {
        let screen = UIScreen.main
        if value < 0 {
          if let original = self.originalBrightness {
            screen.brightness = original
            self.originalBrightness = nil
          }
        } else {
          if self.originalBrightness == nil {
            self.originalBrightness = screen.brightness
          }
          screen.brightness = CGFloat(min(max(value, 0.05), 1.0))
        }
        result(true)
      }
    case "shareBookFile":
      handleShareBookFile(args: args, result: result)
    case "openBookInNewWindow":
      result(false)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func handleShareBookFile(args: [String: Any]?, result: @escaping FlutterResult) {
    let filePath = args?["filePath"] as? String
    let bytes = (args?["bytes"] as? FlutterStandardTypedData)?.data
    let fileName = (args?["fileName"] as? String) ?? "book.pdf"
    let title = (args?["title"] as? String) ?? "Booklynn Book"

    DispatchQueue.global(qos: .userInitiated).async {
      var activityItems: [Any] = []
      if let path = filePath, !path.isEmpty, FileManager.default.fileExists(atPath: path) {
        activityItems.append(URL(fileURLWithPath: path))
      } else if let data = bytes, !data.isEmpty {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("shared_books", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let safeName = fileName.replacingOccurrences(of: "[^a-zA-Z0-9._-]", with: "_", options: .regularExpression)
        let target = dir.appendingPathComponent(safeName)
        do {
          try data.write(to: target)
          activityItems.append(target)
        } catch {
          DispatchQueue.main.async {
            result(FlutterError(code: "SHARE_ERROR", message: error.localizedDescription, details: nil))
          }
          return
        }
      } else {
        activityItems.append("Reading \"\(title)\" in Booklynn")
      }

      DispatchQueue.main.async {
        guard let presenter = Self.topViewController() else {
          result(false)
          return
        }
        let controller = UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
        if let popover = controller.popoverPresentationController {
          popover.sourceView = presenter.view
          popover.sourceRect = CGRect(
            x: presenter.view.bounds.midX,
            y: presenter.view.bounds.midY,
            width: 0,
            height: 0
          )
          popover.permittedArrowDirections = []
        }
        presenter.present(controller, animated: true) {
          result(true)
        }
      }
    }
  }

  // MARK: - reading_sanctuary/saf

  private func handleSaf(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any]
    switch call.method {
    case "getSystemFonts":
      let families = Set(UIFont.familyNames + ["sans-serif", "serif", "monospace"])
        .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
      result(families)
    case "lookupDictionary":
      let raw = ((args?["text"] as? String) ?? (args?["word"] as? String) ?? "")
        .trimmingCharacters(in: .whitespacesAndNewlines)
      guard !raw.isEmpty,
            UIReferenceLibraryViewController.dictionaryHasDefinition(forTerm: raw),
            let presenter = Self.topViewController() else {
        result(["launched": false])
        return
      }
      let dictVC = UIReferenceLibraryViewController(term: raw)
      presenter.present(dictVC, animated: true) {
        result(["launched": true, "app": "Apple Dictionary"])
      }
    case "translateText":
      result(["launched": false])
    case "getPersistedUriPermissions":
      result([])
    case "isUriPermissionGranted":
      result(false)
    case "releasePersistableUriPermission":
      result(true)
    case "startFolderImportService":
      result(false)
    case "stopFolderImportService":
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: - booklynn/launcher_widgets

  private func handleLauncherWidgets(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let defaults = UserDefaults.standard
    let args = call.arguments as? [String: Any]

    switch call.method {
    case "refreshAfterSignOut":
      defaults.removeObject(forKey: "booklynn_widget_audio_status")
      defaults.removeObject(forKey: "booklynn_listening_catalog")
      defaults.removeObject(forKey: "booklynn_pdf_catalog")
      result(nil)
    case "takeExternalFile":
      if pendingExternalFiles.isEmpty {
        result(nil)
      } else {
        result(pendingExternalFiles.removeFirst())
      }
    case "getReadingCheckIns":
      result(defaults.stringArray(forKey: "booklynn_reading_check_ins") ?? [])
    case "markReadingCheckIn":
      var dates = Set(defaults.stringArray(forKey: "booklynn_reading_check_ins") ?? [])
      let formatter = DateFormatter()
      formatter.calendar = Calendar(identifier: .iso8601)
      formatter.locale = Locale(identifier: "en_US_POSIX")
      formatter.timeZone = TimeZone.current
      formatter.dateFormat = "yyyy-MM-dd"
      dates.insert(formatter.string(from: Date()))
      let sorted = dates.sorted()
      defaults.set(sorted, forKey: "booklynn_reading_check_ins")
      result(sorted)
    case "audioMetadata":
      guard let path = args?["path"] as? String, !path.isEmpty else {
        result(nil)
        return
      }
      extractAudioMetadata(path: path, result: result)
    case "updateCatalog":
      defaults.set((args?["pdfs"] as? String) ?? "[]", forKey: "booklynn_pdf_catalog")
      defaults.set((args?["listening"] as? String) ?? "[]", forKey: "booklynn_listening_catalog")
      result(nil)
    case "refreshPdf":
      result(nil)
    case "widgetRecordings":
      result(defaults.string(forKey: "booklynn_widget_recordings") ?? "[]")
    case "latestTranscript":
      let text = (args?["text"] as? String) ?? ""
      defaults.set(String(text.suffix(1200)), forKey: "booklynn_latest_transcript")
      result(nil)
    case "takeRoute":
      let route = defaults.string(forKey: "booklynn_widget_route")
      defaults.removeObject(forKey: "booklynn_widget_route")
      result(route)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func extractAudioMetadata(path: String, result: @escaping FlutterResult) {
    DispatchQueue.global(qos: .userInitiated).async {
      let url = path.contains("://") ? URL(string: path) : URL(fileURLWithPath: path)
      guard let assetURL = url else {
        DispatchQueue.main.async { result(nil) }
        return
      }
      let asset = AVURLAsset(url: assetURL)
      var title: String?
      var artist: String?
      var albumArtist: String?
      var album: String?
      var pictureData: Data?

      for item in asset.commonMetadata {
        switch item.commonKey {
        case .commonKeyTitle?:
          title = item.stringValue
        case .commonKeyArtist?:
          artist = item.stringValue
        case .commonKeyCreator?:
          if albumArtist == nil { albumArtist = item.stringValue }
        case .commonKeyAlbumName?:
          album = item.stringValue
        case .commonKeyArtwork?:
          if let data = item.dataValue, data.count <= 8 * 1024 * 1024 {
            pictureData = data
          }
        default:
          break
        }
      }

      let durationSeconds = CMTimeGetSeconds(asset.duration)
      let durationMs: Int? = durationSeconds.isFinite && durationSeconds > 0
        ? Int((durationSeconds * 1000.0).rounded())
        : nil

      var payload: [String: Any] = [:]
      if let title { payload["title"] = title }
      if let artist { payload["artist"] = artist }
      if let albumArtist { payload["albumArtist"] = albumArtist }
      if let album { payload["album"] = album }
      if let durationMs { payload["duration"] = durationMs }
      if let pictureData {
        payload["picture"] = FlutterStandardTypedData(bytes: pictureData)
      }

      DispatchQueue.main.async {
        result(payload.isEmpty ? nil : payload)
      }
    }
  }

  // MARK: - reading_sanctuary/reader_speech

  private func handleReaderSpeech(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any]
    switch call.method {
    case "identifySpeechLanguage":
      let sample = String(((args?["text"] as? String) ?? "").prefix(3000))
      let recognizer = NLLanguageRecognizer()
      recognizer.processString(sample)
      let code = recognizer.dominantLanguage?.rawValue
      result(code == NLLanguage.undetermined.rawValue ? nil : code)
    case "takeSpinePhoto":
      openImagePicker(camera: true, returnBytes: true, result: result)
    case "recognizeImage":
      let camera = (args?["camera"] as? Bool) ?? false
      openImagePicker(camera: camera, returnBytes: false, result: result)
    case "dictateQuestion":
      startDictation(result: result)
    case "update":
      updateNowPlaying(args: args)
      result(nil)
    case "stop":
      stopNowPlaying()
      result(nil)
    case "installVoiceData", "openSpeechSettings":
      result(false)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func updateNowPlaying(args: [String: Any]?) {
    speechMediaActive = true
    configureRemoteCommandsIfNeeded()
    let playing = (args?["playing"] as? Bool) ?? false
    let title = (args?["title"] as? String) ?? "Booklynn Read Aloud"
    let positionMs = (args?["position"] as? NSNumber)?.doubleValue ?? 0
    let durationMs = (args?["duration"] as? NSNumber)?.doubleValue ?? 0

    var info: [String: Any] = [
      MPMediaItemPropertyTitle: title,
      MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0,
    ]
    if durationMs > 0 {
      info[MPMediaItemPropertyPlaybackDuration] = durationMs / 1000.0
      info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = positionMs / 1000.0
    }
    MPNowPlayingInfoCenter.default().nowPlayingInfo = info
  }

  private func stopNowPlaying() {
    guard speechMediaActive else { return }
    speechMediaActive = false
    MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
  }

  private func configureRemoteCommandsIfNeeded() {
    guard !remoteCommandsConfigured else { return }
    remoteCommandsConfigured = true
    let center = MPRemoteCommandCenter.shared()
    center.playCommand.addTarget { [weak self] _ in
      guard let self, self.speechMediaActive else { return .commandFailed }
      self.readerSpeechChannel?.invokeMethod("transport", arguments: "play")
      return .success
    }
    center.pauseCommand.addTarget { [weak self] _ in
      guard let self, self.speechMediaActive else { return .commandFailed }
      self.readerSpeechChannel?.invokeMethod("transport", arguments: "pause")
      return .success
    }
    center.nextTrackCommand.addTarget { [weak self] _ in
      guard let self, self.speechMediaActive else { return .commandFailed }
      self.readerSpeechChannel?.invokeMethod("transport", arguments: "next")
      return .success
    }
    center.previousTrackCommand.addTarget { [weak self] _ in
      guard let self, self.speechMediaActive else { return .commandFailed }
      self.readerSpeechChannel?.invokeMethod("transport", arguments: "previous")
      return .success
    }
  }

  // MARK: - Camera / OCR (Vision)

  private func openImagePicker(camera: Bool, returnBytes: Bool, result: @escaping FlutterResult) {
    if pendingImageResult != nil {
      result(FlutterError(code: "OCR_BUSY", message: "Image recognition is already running.", details: nil))
      return
    }
    DispatchQueue.main.async {
      guard let presenter = Self.topViewController() else {
        result(FlutterError(code: "IMAGE_OPEN", message: "No active screen to present picker.", details: nil))
        return
      }
      let sourceType: UIImagePickerController.SourceType =
        (camera && UIImagePickerController.isSourceTypeAvailable(.camera))
        ? .camera
        : .photoLibrary
      guard UIImagePickerController.isSourceTypeAvailable(sourceType) else {
        result(FlutterError(code: "IMAGE_OPEN", message: "Camera or photo library is unavailable.", details: nil))
        return
      }
      self.pendingImageResult = result
      self.pendingImageReturnBytes = returnBytes
      let picker = UIImagePickerController()
      picker.sourceType = sourceType
      picker.delegate = self
      picker.allowsEditing = false
      presenter.present(picker, animated: true)
    }
  }

  func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
    picker.dismiss(animated: true) { [weak self] in
      let callback = self?.pendingImageResult
      self?.pendingImageResult = nil
      callback?(nil)
    }
  }

  func imagePickerController(
    _ picker: UIImagePickerController,
    didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
  ) {
    let image = info[.originalImage] as? UIImage
    let returnBytes = pendingImageReturnBytes
    let callback = pendingImageResult
    pendingImageResult = nil

    picker.dismiss(animated: true) {
      guard let selected = image else {
        callback?(nil)
        return
      }
      if returnBytes {
        if let data = selected.jpegData(compressionQuality: 0.9), data.count <= 32 * 1024 * 1024 {
          callback?(FlutterStandardTypedData(bytes: data))
        } else {
          callback?(FlutterError(code: "IMAGE_OPEN", message: "Photo is empty or exceeds 32 MB.", details: nil))
        }
        return
      }

      guard let cgImage = selected.cgImage else {
        callback?(FlutterError(code: "OCR_FAILED", message: "Could not read selected image.", details: nil))
        return
      }
      DispatchQueue.global(qos: .userInitiated).async {
        let request = VNRecognizeTextRequest { req, err in
          if let err {
            DispatchQueue.main.async {
              callback?(FlutterError(code: "OCR_FAILED", message: err.localizedDescription, details: nil))
            }
            return
          }
          let observations = (req.results as? [VNRecognizedTextObservation]) ?? []
          let text = observations
            .compactMap { $0.topCandidates(1).first?.string }
            .joined(separator: "\n")
          DispatchQueue.main.async {
            callback?(text)
          }
        }
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        do {
          try handler.perform([request])
        } catch {
          DispatchQueue.main.async {
            callback?(FlutterError(code: "OCR_FAILED", message: error.localizedDescription, details: nil))
          }
        }
      }
    }
  }

  // MARK: - Spoken Question Dictation

  private func startDictation(result: @escaping FlutterResult) {
    if pendingDictationResult != nil {
      result(FlutterError(code: "DICTATION_BUSY", message: "Speech recognition is already open.", details: nil))
      return
    }
    pendingDictationResult = result

    SFSpeechRecognizer.requestAuthorization { [weak self] authStatus in
      guard let self else { return }
      guard authStatus == .authorized else {
        DispatchQueue.main.async {
          let cb = self.pendingDictationResult
          self.pendingDictationResult = nil
          cb?(FlutterError(code: "DICTATION_UNAVAILABLE", message: "Allow speech recognition in Settings.", details: nil))
        }
        return
      }
      AVAudioSession.sharedInstance().requestRecordPermission { granted in
        guard granted else {
          DispatchQueue.main.async {
            let cb = self.pendingDictationResult
            self.pendingDictationResult = nil
            cb?(FlutterError(code: "DICTATION_UNAVAILABLE", message: "Allow microphone access in Settings.", details: nil))
          }
          return
        }
        DispatchQueue.main.async {
          self.beginDictationCapture()
        }
      }
    }
  }

  private func beginDictationCapture() {
    guard let recognizer = SFSpeechRecognizer(), recognizer.isAvailable else {
      let cb = pendingDictationResult
      pendingDictationResult = nil
      cb?(FlutterError(code: "DICTATION_UNAVAILABLE", message: "Speech recognition is unavailable.", details: nil))
      return
    }

    do {
      let session = AVAudioSession.sharedInstance()
      try session.setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers, .defaultToSpeaker])
      try session.setActive(true, options: .notifyOthersOnDeactivation)

      let request = SFSpeechAudioBufferRecognitionRequest()
      request.shouldReportPartialResults = true
      dictationRequest = request

      let inputNode = speechEngine.inputNode
      let format = inputNode.outputFormat(forBus: 0)
      inputNode.removeTap(onBus: 0)
      inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak request] buffer, _ in
        request?.append(buffer)
      }

      speechEngine.prepare()
      try speechEngine.start()

      var latestText = ""
      var finished = false
      let finishDictation: (String?) -> Void = { [weak self] text in
        guard let self, !finished else { return }
        finished = true
        self.speechEngine.stop()
        self.speechEngine.inputNode.removeTap(onBus: 0)
        self.dictationRequest?.endAudio()
        self.dictationRequest = nil
        self.dictationTask?.cancel()
        self.dictationTask = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        let cb = self.pendingDictationResult
        self.pendingDictationResult = nil
        cb?(text?.isEmpty == true ? nil : text)
      }

      let timeoutWork = DispatchWorkItem {
        finishDictation(latestText.isEmpty ? nil : latestText)
      }
      DispatchQueue.main.asyncAfter(deadline: .now() + 8.0, execute: timeoutWork)

      dictationTask = recognizer.recognitionTask(with: request) { res, err in
        if let res {
          latestText = res.bestTranscription.formattedString.trimmingCharacters(in: .whitespacesAndNewlines)
          if res.isFinal {
            timeoutWork.cancel()
            finishDictation(latestText)
          }
        } else if err != nil {
          timeoutWork.cancel()
          finishDictation(latestText.isEmpty ? nil : latestText)
        }
      }
    } catch {
      let cb = pendingDictationResult
      pendingDictationResult = nil
      cb?(FlutterError(code: "DICTATION_UNAVAILABLE", message: error.localizedDescription, details: nil))
    }
  }

  static func topViewController() -> UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let root = scenes.flatMap { $0.windows }.first { $0.isKeyWindow }?.rootViewController
      ?? scenes.flatMap { $0.windows }.first?.rootViewController
    var current = root
    while let presented = current?.presentedViewController {
      current = presented
    }
    return current
  }
}

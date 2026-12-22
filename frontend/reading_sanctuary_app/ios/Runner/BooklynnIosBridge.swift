import AVFoundation
import CoreFoundation
import CryptoKit
import Flutter
import MediaPlayer
import NaturalLanguage
import PDFKit
import Speech
import UIKit
import UniformTypeIdentifiers
import Vision
import WidgetKit

final class BooklynnIosBridge: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate, UIDocumentPickerDelegate {
  static let shared = BooklynnIosBridge()

  private var pendingExternalFiles: [[String: Any]] = []
  private var pendingWidgetRoute: String?
  private var launcherWidgetsChannel: FlutterMethodChannel?
  private var widgetPlaybackChannel: FlutterMethodChannel?
  private var readerSpeechChannel: FlutterMethodChannel?
  private var widgetCommandObserverInstalled = false

  private struct ReaderCacheJob {
    let fileId: String
    let localPath: String?
    let format: String
    let pages: [String: String]?
    let spineIndices: [String: NSNumber]?
    let totalPages: Int
    let currentPage: Int
    let owner: String
  }

  private static let maxReaderCatalogBooks = 24

  private var widgetDefaults: UserDefaults? { BooklynnWidgetGroup.defaults }
  private let widgetIOQueue = DispatchQueue(label: "com.booklynn.widget.io", qos: .utility)
  private let readerCacheQueue = DispatchQueue(label: "com.booklynn.reader.cache", qos: .utility)
  private let readerCacheLock = NSLock()
  private var pendingReaderCacheJobs: [ReaderCacheJob] = []
  private var isDrainingReaderCache = false

  private func currentAccountId() -> String? {
    let defaults = UserDefaults.standard
    let hasSession = defaults.bool(forKey: "flutter.booklynn_secure_session") ||
      !(defaults.string(forKey: "flutter.sanctuary_auth_token") ?? "").isEmpty
    guard hasSession,
          let rawUser = defaults.string(forKey: "flutter.sanctuary_auth_user"),
          let data = rawUser.data(using: .utf8),
          let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
      return nil
    }
    let rawId = (obj["userId"] as? String)
      ?? (obj["id"] as? String)
      ?? (obj["userId"] as? NSNumber)?.stringValue
      ?? (obj["id"] as? NSNumber)?.stringValue
      ?? ""
    guard !rawId.isEmpty,
          rawId.range(of: "^[A-Za-z0-9_.-]+$", options: .regularExpression) != nil else {
      return nil
    }
    return rawId
  }

  private static func localDayString(from date: Date = Date()) -> String {
    let formatter = DateFormatter()
    formatter.calendar = Calendar(identifier: .iso8601)
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = TimeZone.current
    formatter.dateFormat = "yyyy-MM-dd"
    return formatter.string(from: date)
  }

  private static func consecutiveDayCount(dates: Set<String>) -> Int {
    guard !dates.isEmpty else { return 0 }
    var cursor = Date()
    let todayKey = localDayString(from: cursor)
    if !dates.contains(todayKey) {
      cursor = Calendar.current.date(byAdding: .day, value: -1, to: cursor) ?? cursor
    }
    var count = 0
    while dates.contains(localDayString(from: cursor)) {
      count += 1
      guard let prev = Calendar.current.date(byAdding: .day, value: -1, to: cursor) else {
        break
      }
      cursor = prev
    }
    return count
  }

  private func scopedKey(_ base: String, accountId: String? = nil) -> String {
    let owner = accountId ?? currentAccountId() ?? "signed-out"
    return "\(base)_\(owner)"
  }

  private var originalBrightness: CGFloat?
  private var pendingImageResult: FlutterResult?
  private var pendingImageReturnBytes = false
  private var pendingFolderPickerResult: FlutterResult?
  private var remoteCommandsConfigured = false
  private var speechMediaActive = false
  private var speechCover: String?
  private var speechArtwork: MPMediaItemArtwork?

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

    let playbackChannel = FlutterMethodChannel(
      name: "booklynn/widget_playback",
      binaryMessenger: messenger
    )
    widgetPlaybackChannel = playbackChannel
    playbackChannel.setMethodCallHandler { [weak self] call, result in
      self?.handleWidgetPlayback(call, result: result)
    }
    installWidgetCommandObserversIfNeeded()

    let speechChannel = FlutterMethodChannel(
      name: "reading_sanctuary/reader_speech",
      binaryMessenger: messenger
    )
    readerSpeechChannel = speechChannel
    speechChannel.setMethodCallHandler { [weak self] call, result in
      self?.handleReaderSpeech(call, result: result)
    }
  }

  private func installWidgetCommandObserversIfNeeded() {
    guard !widgetCommandObserverInstalled else { return }
    widgetCommandObserverInstalled = true
    NotificationCenter.default.addObserver(
      forName: BooklynnWidgetGroup.audioCommandNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      self?.notifyWidgetPlaybackAvailable()
    }
    NotificationCenter.default.addObserver(
      forName: UIApplication.didBecomeActiveNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      self?.notifyWidgetPlaybackAvailable()
    }
    CFNotificationCenterAddObserver(
      CFNotificationCenterGetDarwinNotifyCenter(),
      Unmanaged.passUnretained(self).toOpaque(),
      { _, _, _, _, _ in
        DispatchQueue.main.async {
          BooklynnIosBridge.shared.notifyWidgetPlaybackAvailable()
        }
      },
      BooklynnWidgetGroup.darwinAudioCommandName,
      nil,
      .deliverImmediately
    )
  }

  func notifyWidgetPlaybackAvailable() {
    widgetPlaybackChannel?.invokeMethod("available", arguments: nil)
  }

  // MARK: - Widget Deep Link Routing

  @discardableResult
  func enqueueWidgetURL(_ url: URL) -> Bool {
    guard !url.isFileURL else { return false }
    let scheme = url.scheme?.lowercased()
    guard scheme == "booklynn" || scheme == "readingsanctuary" else { return false }
    guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
      return false
    }
    let routeParam = components.queryItems?.first(where: { $0.name == "route" })?.value
    let resolvedRoute: String?
    if let routeParam, routeParam.hasPrefix("/"), !routeParam.hasPrefix("//"),
       !routeParam.contains("\\"), URLComponents(string: routeParam)?.host == nil {
      resolvedRoute = routeParam
    } else if url.host == "widget" {
      resolvedRoute = "/home"
    } else {
      resolvedRoute = nil
    }
    guard let target = resolvedRoute else { return false }
    pendingWidgetRoute = target
    DispatchQueue.main.async { [weak self] in
      self?.launcherWidgetsChannel?.invokeMethod("widgetRouteAvailable", arguments: nil)
    }
    return true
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

  // MARK: - iOS Folder Library

  private func pickFolder(result: @escaping FlutterResult) {
    if pendingFolderPickerResult != nil {
      result(FlutterError(code: "FOLDER_PICKER_BUSY", message: "A folder picker is already open.", details: nil))
      return
    }
    pendingFolderPickerResult = result
    let picker: UIDocumentPickerViewController
    if #available(iOS 14.0, *) {
      picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)
    } else {
      picker = UIDocumentPickerViewController(documentTypes: ["public.folder"], in: .open)
    }
    picker.delegate = self
    picker.allowsMultipleSelection = false
    DispatchQueue.main.async {
      guard let presenter = Self.topViewController() else {
        self.pendingFolderPickerResult = nil
        result(FlutterError(code: "FOLDER_PICKER", message: "No screen is available to pick a folder.", details: nil))
        return
      }
      presenter.present(picker, animated: true)
    }
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    guard let result = pendingFolderPickerResult else { return }
    pendingFolderPickerResult = nil
    guard let url = urls.first else {
      result(nil)
      return
    }
    let accessing = url.startAccessingSecurityScopedResource()
    defer { if accessing { url.stopAccessingSecurityScopedResource() } }
    do {
      let bookmark = try url.bookmarkData(
        options: .minimalBookmark,
        includingResourceValuesForKeys: nil,
        relativeTo: nil
      )
      let folderId = UUID().uuidString.lowercased()
      UserDefaults.standard.set(bookmark, forKey: "booklynn_ios_folder_\(folderId)")
      let name = url.lastPathComponent.isEmpty ? "Books" : url.lastPathComponent
      result([
        "id": folderId,
        "name": name,
        "pathOrUri": "ios-folder://\(folderId)",
        "folderType": "custom",
        "status": "active",
      ])
    } catch {
      result(FlutterError(code: "FOLDER_PICKER", message: error.localizedDescription, details: nil))
    }
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    pendingFolderPickerResult?(nil)
    pendingFolderPickerResult = nil
  }

  private func resolveFolderBookmark(folderId: String) -> URL? {
    guard let uuid = UUID(uuidString: folderId) else { return nil }
    let key = "booklynn_ios_folder_\(uuid.uuidString.lowercased())"
    let legacyKey = "booklynn_ios_folder_\(uuid.uuidString)"
    guard let bookmark = UserDefaults.standard.data(forKey: key) ?? UserDefaults.standard.data(forKey: legacyKey) else {
      return nil
    }
    var stale = false
    guard let url = try? URL(
      resolvingBookmarkData: bookmark,
      options: [],
      relativeTo: nil,
      bookmarkDataIsStale: &stale
    ) else {
      return nil
    }
    if stale {
      let accessing = url.startAccessingSecurityScopedResource()
      defer { if accessing { url.stopAccessingSecurityScopedResource() } }
      guard let refreshed = try? url.bookmarkData(
        options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil
      ) else { return nil }
      UserDefaults.standard.set(refreshed, forKey: key)
    }
    return url
  }

  private func resolveIosFolderFile(uri: String) -> (url: URL, bookmarkId: String, root: URL, accessing: Bool)? {
    guard let components = URLComponents(string: uri),
          let folderId = components.host,
          let root = resolveFolderBookmark(folderId: folderId) else {
      return nil
    }
    let relative = components.percentEncodedPath
      .removingPercentEncoding?
      .trimmingCharacters(in: CharacterSet(charactersIn: "/")) ?? ""
    guard !relative.isEmpty,
          !relative.split(separator: "/").contains(where: { $0 == ".." || $0 == "." }) else { return nil }
    var url = root
    for component in relative.split(separator: "/") {
      url.appendPathComponent(String(component), isDirectory: false)
    }
    let accessing = root.startAccessingSecurityScopedResource()
    let rootPath = root.resolvingSymlinksInPath().standardizedFileURL.path
    guard url.resolvingSymlinksInPath().standardizedFileURL.path.hasPrefix(rootPath + "/") else {
      if accessing { root.stopAccessingSecurityScopedResource() }
      return nil
    }
    return (url, folderId, root, accessing)
  }

  private func scanFolder(folderId: String, supportedExtensions: Set<String>, result: @escaping FlutterResult) {
    guard let root = resolveFolderBookmark(folderId: folderId) else {
      result(FlutterError(code: "FOLDER_ACCESS", message: "Folder access expired. Select the folder again.", details: nil))
      return
    }
    let accessing = root.startAccessingSecurityScopedResource()
    defer { if accessing { root.stopAccessingSecurityScopedResource() } }
    var enumerationError: Error?
    guard let enumerator = FileManager.default.enumerator(
      at: root,
      includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey],
      options: [.skipsHiddenFiles],
      errorHandler: { _, error in
        enumerationError = error
        return false
      }
    ) else {
      result(FlutterError(code: "FOLDER_SCAN", message: "Unable to read the selected folder.", details: nil))
      return
    }
    var files: [[String: Any]] = []
    var pendingCloudFiles: [String] = []
    var cloudDownloadErrors: [String] = []
    for case let url as URL in enumerator {
      guard let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey]),
            values.isDirectory != true else {
        continue
      }
      let ext = url.pathExtension.lowercased()
      guard supportedExtensions.contains(ext) else { continue }
      if let cloud = try? url.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey]),
         cloud.isUbiquitousItem == true,
         cloud.ubiquitousItemDownloadingStatus == .notDownloaded {
        do {
          try FileManager.default.startDownloadingUbiquitousItem(at: url)
          pendingCloudFiles.append(url.lastPathComponent)
        } catch {
          cloudDownloadErrors.append("\(url.lastPathComponent): \(error.localizedDescription)")
        }
        continue
      }
      let rootPath = root.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
      let fullPath = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
      let relative = fullPath.hasPrefix(rootPath)
        ? String(fullPath.dropFirst(rootPath.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        : url.lastPathComponent
      let encoded = relative.split(separator: "/").map {
        String($0).addingPercentEncoding(withAllowedCharacters: CharacterSet.urlPathAllowed.subtracting(CharacterSet(charactersIn: "/?#%"))) ?? String($0)
      }.joined(separator: "/")
      let modified = values.contentModificationDate ?? Date(timeIntervalSince1970: 0)
      files.append([
        "id": UUID().uuidString,
        "name": url.lastPathComponent,
        "pathOrUri": "ios-folder://\(folderId)/\(encoded)",
        "extension": ext,
        "sizeBytes": values.fileSize ?? 0,
        "lastModifiedMs": Int64(modified.timeIntervalSince1970 * 1000),
        "parentFolderIdentifier": "ios-folder://\(folderId)",
        "hasReliableMetadata": values.fileSize != nil && values.contentModificationDate != nil,
      ])
    }
    if let error = enumerationError {
      result(FlutterError(code: "FOLDER_SCAN", message: error.localizedDescription, details: nil))
      return
    }
    if !cloudDownloadErrors.isEmpty {
      result(FlutterError(code: "ICLOUD_DOWNLOAD", message: cloudDownloadErrors.joined(separator: "; "), details: nil))
      return
    }
    if !pendingCloudFiles.isEmpty {
      result(FlutterError(code: "ICLOUD_PENDING", message: "Downloading \(pendingCloudFiles.count) iCloud file(s). Rescan after downloads finish in Files.", details: nil))
      return
    }
    result(files)
  }

  private func readIosFolderFile(uri: String, maxBytes: Int, result: @escaping FlutterResult) {
    guard let resolved = resolveIosFolderFile(uri: uri) else {
      result(nil)
      return
    }
    defer { if resolved.accessing { resolved.root.stopAccessingSecurityScopedResource() } }
    guard let handle = try? FileHandle(forReadingFrom: resolved.url) else {
      result(nil)
      return
    }
    defer { handle.closeFile() }
    do {
      let data = try handle.read(upToCount: max(0, maxBytes)) ?? Data()
      result(FlutterStandardTypedData(bytes: data))
    } catch {
      result(FlutterError(code: "FILE_READ", message: error.localizedDescription, details: nil))
    }
  }

  private var iosFolderStreamSessions: [String: (handle: FileHandle, root: URL, accessing: Bool)] = [:]

  private func openIosFolderStream(uri: String, result: @escaping FlutterResult) {
    guard let resolved = resolveIosFolderFile(uri: uri) else {
      result(nil)
      return
    }
    guard let handle = try? FileHandle(forReadingFrom: resolved.url) else {
      if resolved.accessing { resolved.root.stopAccessingSecurityScopedResource() }
      result(nil)
      return
    }
    let sessionId = UUID().uuidString
    iosFolderStreamSessions[sessionId] = (handle, resolved.root, resolved.accessing)
    result(sessionId)
  }

  private func readIosFolderStreamChunk(sessionId: String, length: Int, result: @escaping FlutterResult) {
    guard let session = iosFolderStreamSessions[sessionId] else {
      result(FlutterError(code: "STREAM_CLOSED", message: "File stream is no longer open.", details: nil))
      return
    }
    do {
      let data = try session.handle.read(upToCount: max(0, length)) ?? Data()
      result(FlutterStandardTypedData(bytes: data))
    } catch {
      result(FlutterError(code: "FILE_READ", message: error.localizedDescription, details: nil))
    }
  }

  private func closeIosFolderStream(sessionId: String, result: @escaping FlutterResult) {
    guard let session = iosFolderStreamSessions.removeValue(forKey: sessionId) else {
      result(nil)
      return
    }
    session.handle.closeFile()
    if session.accessing {
      session.root.stopAccessingSecurityScopedResource()
    }
    result(nil)
  }

  private func computeIosFolderSha256(uri: String, result: @escaping FlutterResult) {
    guard let resolved = resolveIosFolderFile(uri: uri) else {
      result(nil)
      return
    }
    guard let handle = try? FileHandle(forReadingFrom: resolved.url) else {
      if resolved.accessing { resolved.root.stopAccessingSecurityScopedResource() }
      result(nil)
      return
    }
    defer {
      handle.closeFile()
      if resolved.accessing {
        resolved.root.stopAccessingSecurityScopedResource()
      }
    }
    do {
      var digest = SHA256()
      while let chunk = try handle.read(upToCount: 1024 * 1024), !chunk.isEmpty {
        digest.update(data: chunk)
      }
      result(digest.finalize().map { String(format: "%02x", $0) }.joined())
    } catch {
      result(FlutterError(code: "FILE_HASH", message: error.localizedDescription, details: nil))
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
    case "pickFolder":
      pickFolder(result: result)
    case "verifyFolder":
      let folderId = (args?["folderId"] as? String) ?? ""
      if let root = resolveFolderBookmark(folderId: folderId) {
        let accessing = root.startAccessingSecurityScopedResource()
        defer { if accessing { root.stopAccessingSecurityScopedResource() } }
        result((try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) != nil)
      } else {
        result(false)
      }
    case "releaseFolder":
      let folderId = (args?["folderId"] as? String) ?? ""
      if let uuid = UUID(uuidString: folderId) {
        UserDefaults.standard.removeObject(forKey: "booklynn_ios_folder_\(uuid.uuidString.lowercased())")
        UserDefaults.standard.removeObject(forKey: "booklynn_ios_folder_\(uuid.uuidString)")
      }
      result(true)
    case "scanFolder":
      let folderId = (args?["folderId"] as? String) ?? ""
      let rawExtensions = (args?["extensions"] as? [String]) ?? ["pdf", "epub", "docx", "txt", "mp3", "m4b", "m4a"]
      let supported = Set(rawExtensions.map {
        $0.lowercased().replacingOccurrences(of: ".", with: "")
      })
      DispatchQueue.global(qos: .userInitiated).async {
        self.scanFolder(folderId: folderId, supportedExtensions: supported) { value in
          DispatchQueue.main.async { result(value) }
        }
      }
    case "readFileHeader":
      let uri = (args?["uri"] as? String) ?? ""
      let maxBytes = (args?["length"] as? NSNumber)?.intValue ?? 12
      readIosFolderFile(uri: uri, maxBytes: maxBytes, result: result)
    case "openDocumentStream":
      let uri = (args?["uri"] as? String) ?? ""
      openIosFolderStream(uri: uri, result: result)
    case "readDocumentStreamChunk":
      let sessionId = (args?["sessionId"] as? String) ?? ""
      let length = (args?["length"] as? NSNumber)?.intValue ?? 65536
      readIosFolderStreamChunk(sessionId: sessionId, length: length, result: result)
    case "closeDocumentStream":
      let sessionId = (args?["sessionId"] as? String) ?? ""
      closeIosFolderStream(sessionId: sessionId, result: result)
    case "computeDocumentSha256":
      let uri = (args?["uri"] as? String) ?? ""
      computeIosFolderSha256(uri: uri, result: result)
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
    let shared = widgetDefaults
    let args = call.arguments as? [String: Any]
    let owner = currentAccountId()

    if let previous = shared?.string(forKey: "widget_account_id"), previous != owner,
       call.method != "refreshAfterSignOut" && call.method != "widgetDiagnostics" {
      clearSharedWidgetState()
    }
    switch call.method {
    case "refreshAfterSignOut":
      for legacyKey in [
        "booklynn_widget_audio_status",
        "booklynn_listening_catalog",
        "booklynn_pdf_catalog",
        "booklynn_reading_check_ins",
        "booklynn_widget_recordings",
        "booklynn_latest_transcript",
      ] {
        defaults.removeObject(forKey: legacyKey)
      }
      clearSharedWidgetState()
      result(nil)
    case "takeExternalFile":
      if pendingExternalFiles.isEmpty {
        result(nil)
      } else {
        result(pendingExternalFiles.removeFirst())
      }
    case "getReadingCheckIns":
      guard let owner else {
        result([])
        return
      }
      let checkInsKey = scopedKey("booklynn_reading_check_ins", accountId: owner)
      let saved = defaults.stringArray(forKey: checkInsKey)
        ?? shared?.stringArray(forKey: "reading_check_in_dates")
        ?? []
      result(saved)
    case "markReadingCheckIn":
      guard let owner else {
        result([])
        return
      }
      let checkInsKey = scopedKey("booklynn_reading_check_ins", accountId: owner)
      var dates = Set(
        defaults.stringArray(forKey: checkInsKey)
          ?? shared?.stringArray(forKey: "reading_check_in_dates")
          ?? []
      )
      let todayKey = Self.localDayString()
      dates.insert(todayKey)
      let sorted = dates.sorted()
      let localStreak = Self.consecutiveDayCount(dates: dates)
      let existingSyncedDate = shared?.string(forKey: "streak_synced_date") ?? ""
      let existingStreak = max(0, shared?.integer(forKey: "reading_streak") ?? 0)
      let resolvedStreak = (existingSyncedDate == todayKey || existingSyncedDate == Self.localDayString(from: Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date()))
        ? max(localStreak, existingStreak)
        : localStreak
      defaults.set(sorted, forKey: checkInsKey)
      shared?.set(sorted, forKey: "reading_check_in_dates")
      shared?.set(resolvedStreak, forKey: "reading_streak")
      shared?.set(true, forKey: "streak_checked_in_today")
      shared?.set(todayKey, forKey: "streak_synced_date")
      shared?.set(true, forKey: "signed_in")
      shared?.synchronize()
      reloadWidgets(kinds: ["ReadingStreakWidget"])
      result(sorted)
    case "syncStreak":
      let argOwner = (args?["accountId"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
      guard let active = owner, argOwner == active else {
        result(nil)
        return
      }
      let resolvedOwner: String? = active

      let todayKey = Self.localDayString()
      let syncedDate = ((args?["syncedDate"] as? String)?.isEmpty == false)
        ? (args?["syncedDate"] as? String ?? todayKey)
        : todayKey

      var mergedDates = Set<String>()
      if let resolvedOwner {
        let checkInsKey = scopedKey("booklynn_reading_check_ins", accountId: resolvedOwner)
        mergedDates.formUnion(defaults.stringArray(forKey: checkInsKey) ?? [])
        if let incomingDates = args?["dates"] as? [String] {
          for date in incomingDates where !date.isEmpty {
            mergedDates.insert(date)
          }
        }
        let sortedDates = mergedDates.sorted()
        if !sortedDates.isEmpty {
          defaults.set(sortedDates, forKey: checkInsKey)
          shared?.set(sortedDates, forKey: "reading_check_in_dates")
        }
      } else if let incomingDates = args?["dates"] as? [String] {
        let sortedDates = Set(incomingDates.filter { !$0.isEmpty }).sorted()
        if !sortedDates.isEmpty {
          shared?.set(sortedDates, forKey: "reading_check_in_dates")
        }
      }

      if let frozenDates = args?["frozenDates"] as? [String] {
        let sortedFrozen = Set(frozenDates.filter { !$0.isEmpty }).sorted()
        shared?.set(sortedFrozen, forKey: "reading_frozen_dates")
      }
      if let streak = (args?["streak"] as? NSNumber)?.intValue {
        shared?.set(max(0, streak), forKey: "reading_streak")
      }
      if let checkedToday = args?["checkedInToday"] as? Bool {
        shared?.set(checkedToday, forKey: "streak_checked_in_today")
      }
      if let resolvedOwner {
        shared?.set(resolvedOwner, forKey: "widget_account_id")
      }
      if let longest = (args?["longestStreak"] as? NSNumber)?.intValue {
        shared?.set(max(0, longest), forKey: "reading_longest_streak")
      } else if let streak = (args?["streak"] as? NSNumber)?.intValue {
        shared?.set(max(0, streak), forKey: "reading_longest_streak")
      }
      if let lastActive = args?["lastActiveDate"] as? String, !lastActive.isEmpty {
        shared?.set(lastActive, forKey: "streak_last_active_date")
        if shared?.object(forKey: "reading_longest_streak") == nil {
          shared?.set(max(0, (args?["streak"] as? NSNumber)?.intValue ?? 0), forKey: "reading_longest_streak")
        }
      }
      if let totalActive = (args?["totalActiveDays"] as? NSNumber)?.intValue {
        shared?.set(max(0, totalActive), forKey: "streak_total_active_days")
      }
      shared?.set(syncedDate, forKey: "streak_synced_date")
      shared?.set(true, forKey: "signed_in")
      shared?.synchronize()
      reloadWidgets(kinds: ["ReadingStreakWidget", "ReadingCalendarWidget"])
      result(nil)
    case "audioMetadata":
      guard let path = args?["path"] as? String, !path.isEmpty else {
        result(nil)
        return
      }
      extractAudioMetadata(path: path, result: result)
    case "syncAudioShelf":
      guard let owner, owner == (args?["accountId"] as? String),
            let listening = args?["listening"] as? String else { result(nil); return }
      updateSharedCatalogs(owner: owner, pdfsJson: "", listeningJson: listening, authToken: nil)
      result(nil)
    case "updateCatalog":
      guard let catalogOwner = owner, args?["accountId"] as? String == catalogOwner else {
        result(nil)
        return
      }
      let pdfsJson = (args?["pdfs"] as? String) ?? "[]"
      let listeningJson = (args?["listening"] as? String) ?? "[]"
      let authToken = args?["authToken"] as? String
      if let owner {
        defaults.set(pdfsJson, forKey: scopedKey("booklynn_pdf_catalog", accountId: owner))
        defaults.set(listeningJson, forKey: scopedKey("booklynn_listening_catalog", accountId: owner))
        shared?.set(owner, forKey: "widget_account_id")
      }
      updateSharedCatalogs(owner: catalogOwner, pdfsJson: pdfsJson, listeningJson: listeningJson, authToken: authToken)
      result(nil)
    case "refreshPdf":
      reloadWidgets(kinds: ["ReaderWidget"])
      result(nil)
    case "widgetDiagnostics":
      let available = shared != nil && BooklynnWidgetGroup.containerURL != nil
      let matched = owner != nil && owner == shared?.string(forKey: "widget_account_id")
      WidgetCenter.shared.getCurrentConfigurations { outcome in
        let count = (try? outcome.get().count) ?? -1
        DispatchQueue.main.async {
          result(["sharedContainer": available, "accountMatches": matched, "installed": count])
        }
      }
    case "saveWidgetSnapshot":
      let allowedKinds: Set<String> = [
        "now_playing", "shelf", "reader", "streak", "voice", "today", "goals", "calendar", "bookshelf",
      ]
      guard let owner, let shared,
            let kind = args?["kind"] as? String, allowedKinds.contains(kind),
            let json = args?["json"] as? String, let bytes = json.data(using: .utf8),
            let envelope = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any],
            envelope["accountId"] as? String == owner, envelope["kind"] as? String == kind,
            envelope["schemaVersion"] as? Int == BooklynnWidgetGroup.snapshotSchemaVersion,
            let version = envelope["dataVersion"] as? NSNumber,
            envelope["data"] is [String: Any] else {
        result(FlutterError(code: "widget_snapshot_unavailable", message: "Check account and App Group access.", details: nil))
        return
      }
      if let prior = shared.string(forKey: "widget_account_id"), prior != owner {
        clearSharedWidgetState()
      }
      if let previous = BooklynnWidgetGroup.snapshotData(kind: kind, defaults: shared),
         let old = previous["dataVersion"] as? NSNumber, old.int64Value > version.int64Value {
        result(nil)
        return
      }
      shared.set(owner, forKey: "widget_account_id")
      if kind == "now_playing", let payload = envelope["data"] as? [String: Any] {
        let keys = ["title":"now_playing_title","author":"now_playing_author","subtitle":"now_playing_subtitle",
                    "cover":"now_playing_cover","route":"now_playing_route","audiobookId":"audiobook_id",
                    "isPlaying":"is_playing","positionMs":"position_ms","durationMs":"duration_ms",
                    "speed":"now_playing_speed","skipBackwardMs":"skip_backward_ms","skipForwardMs":"skip_forward_ms"]
        for (field,key) in keys { shared.set(payload[field], forKey:key) }
      }
      shared.set(json, forKey: "widget_snapshot_\(kind)")
      shared.set(envelope["theme"] as? String ?? "light", forKey: "widget_snapshot_theme")
      shared.set(true, forKey: "signed_in")
      shared.synchronize()
      let kindMap: [String: [String]] = [
        "now_playing": ["AudiobookNowPlayingWidget", "AudiobookShelfWidget"],
        "shelf": ["AudiobookShelfWidget"],
        "reader": ["ReaderWidget"],
        "streak": ["ReadingStreakWidget", "ReadingCalendarWidget"],
        "voice": ["TranscriptWidget"],
        "today": ["TodayActivityWidget", "ReadingCalendarWidget", "ReadingStreakWidget"],
        "goals": ["ReadingGoalsWidget", "TodayActivityWidget"],
        "calendar": ["ReadingCalendarWidget", "ReadingStreakWidget"],
        "bookshelf": ["PersonalBookshelfWidget"],
      ]
      reloadWidgets(kinds: kindMap[kind])
      result(nil)
    case "saveBookshelfImage":
      guard let owner, owner == (args?["accountId"] as? String),
            owner == shared?.string(forKey: "widget_account_id"),
            let fileName = args?["fileName"] as? String,
            let base64 = args?["base64"] as? String,
            let container = BooklynnWidgetGroup.containerURL else {
        result("")
        return
      }
      let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
      let safeName = owner.utf8.map { String(format: "%02x", $0) }.joined() + "_" + String(fileName.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" })
      guard !safeName.isEmpty,
            let decoded = Data(base64Encoded: base64), UIImage(data: decoded) != nil else {
        result("")
        return
      }
      let dir = container.appendingPathComponent("widget_bookshelves", isDirectory: true)
      do {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let fileURL = dir.appendingPathComponent("\(safeName).png")
        try decoded.write(to: fileURL, options: .atomic)
        result("widget_bookshelves/\(safeName).png")
      } catch {
        result("")
      }
    case "widgetRecordings":
      guard let owner else {
        result("[]")
        return
      }
      result(defaults.string(forKey: scopedKey("booklynn_widget_recordings", accountId: owner)) ?? "[]")
    case "latestTranscript":
      let text = String(((args?["text"] as? String) ?? "").suffix(1200))
      if let owner {
        defaults.set(text, forKey: scopedKey("booklynn_latest_transcript", accountId: owner))
        shared?.set(owner, forKey: "widget_account_id")
      }
      shared?.set(text, forKey: "latest_transcript")
      shared?.set((args?["hidePreviews"] as? Bool) ?? false, forKey: "widget_hide_transcript_previews")
      shared?.set(true, forKey: "signed_in")
      shared?.synchronize()
      reloadWidgets(kinds: ["TranscriptWidget"])
      result(nil)
    case "cacheWidgetCover":
      let source = (args?["source"] as? String) ?? ""
      let authToken = args?["authToken"] as? String
      if source.isEmpty {
        result("")
        return
      }
      widgetIOQueue.async { [weak self] in
        let cached = self?.cacheCoverImage(source: source, authToken: authToken) ?? ""
        DispatchQueue.main.async {
          result(cached)
        }
      }
    case "cacheReaderPages":
      guard let account = owner, account == (args?["accountId"] as? String), let fileId = args?["fileId"] as? String, !fileId.isEmpty else {
        result(nil)
        return
      }
      let job = ReaderCacheJob(
        fileId: fileId,
        localPath: args?["localFilePath"] as? String,
        format: ((args?["format"] as? String) ?? "PDF").uppercased(),
        pages: args?["pages"] as? [String: String],
        spineIndices: args?["spineIndices"] as? [String: NSNumber],
        totalPages: (args?["totalPages"] as? NSNumber)?.intValue ?? 0,
        currentPage: (args?["currentPage"] as? NSNumber)?.intValue ?? 1,
        owner: account
      )
      enqueueReaderCache(job)
      result(nil)
    case "syncReaderPosition":
      guard let account = owner, account == (args?["accountId"] as? String), let fileId = args?["fileId"] as? String, !fileId.isEmpty,
            let shared else {
        result(nil)
        return
      }
      let page = max(1, (args?["page"] as? NSNumber)?.intValue ?? 1)
      let format = ((args?["format"] as? String) ?? "PDF").uppercased()
      let suppliedTotal = (args?["totalPages"] as? NSNumber)?.intValue ?? 0
      let cachedTotal = BooklynnReaderCache.totalPages(fileId: fileId) ?? 0
      let totalPages = max(suppliedTotal, cachedTotal)
      let title = (args?["title"] as? String) ?? ""
      let bookId = (args?["bookId"] as? String) ?? ""
      let route = (args?["route"] as? String) ?? ""
      let text = (args?["text"] as? String) ?? ""
      let progress = (args?["progress"] as? NSNumber)?.doubleValue
      let updatedAtMs = (args?["updatedAtMs"] as? NSNumber)?.int64Value
        ?? Int64(Date().timeIntervalSince1970 * 1000.0)
      if shared.string(forKey: "reader_file_id") == fileId,
         let previous = shared.object(forKey: "reader_updated_at_ms") as? NSNumber,
         previous.int64Value > updatedAtMs {
        result(nil)
        return
      }
      shared.set(args?["cover"] as? String ?? "", forKey: "reader_cover")
      shared.set("", forKey: "reader_text")
      shared.set(0, forKey: "reader_total_pages")
      let cachedText = BooklynnReaderCache.loadPageText(fileId: fileId, page: page)
      let cachedImage = BooklynnReaderCache.loadPageImage(fileId: fileId, page: page)
      let effectiveText = (cachedText?.isEmpty == false) ? (cachedText ?? text) : text
      if let owner {
        shared.set(owner, forKey: "widget_account_id")
      }

      shared.set(true, forKey: "signed_in")
      shared.set(false, forKey: "reader_browsing")
      shared.set(0, forKey: "reader_char_offset")
      if !bookId.isEmpty { shared.set(bookId, forKey: "reader_book_id") }
      shared.set(fileId, forKey: "reader_file_id")
      shared.set((args?["downloaded"] as? Bool) == true || cachedTotal > 0, forKey: "reader_downloaded")
      if !title.isEmpty { shared.set(title, forKey: "reader_title") }
      shared.set(format, forKey: "reader_format")
      if !route.isEmpty { shared.set(route, forKey: "reader_route") }
      shared.set(updatedAtMs, forKey: "reader_updated_at_ms")
      shared.set(page, forKey: "reader_page")
      if totalPages > 0 { shared.set(totalPages, forKey: "reader_total_pages") }
      if let progress {
        shared.set(progress, forKey: "reader_progress")
      } else if totalPages > 0 {
        shared.set(min(100.0, max(0.0, Double(page) * 100.0 / Double(totalPages))), forKey: "reader_progress")
      }
      if !effectiveText.isEmpty {
        shared.set(effectiveText, forKey: "reader_text")
        shared.removeObject(forKey: "reader_page_image")
      } else if let cachedImage {
        shared.set("", forKey: "reader_text")
        shared.set(cachedImage, forKey: "reader_page_image")
      } else {
        shared.removeObject(forKey: "reader_page_image")
      }
      // Only navigation originating in the widget belongs in the inbound queue.
      // App updates carry CFIs that cannot be reconstructed from cached pages.
      BooklynnReaderCache.updateCatalogEntry(
        defaults: shared,
        fileId: fileId,
        page: page,
        totalPages: totalPages,
        text: effectiveText.isEmpty ? nil : effectiveText,
        updatedAtMs: updatedAtMs
      )
      shared.synchronize()
      reloadWidgets(kinds: ["ReaderWidget"])
      result(nil)
    case "getWidgetReaderPositions":
      guard let shared, let owner, shared.string(forKey: "widget_account_id") == owner else {
        result([:])
        return
      }
      result(BooklynnReaderCache.allWidgetPositions(defaults: shared))
    case "getWidgetReaderPosition":
      guard let owner, shared?.string(forKey: "widget_account_id") == owner, let fileId = args?["fileId"] as? String, !fileId.isEmpty,
            let shared else {
        result(nil)
        return
      }
      result(BooklynnReaderCache.savedWidgetPosition(defaults: shared, fileId: fileId))
    case "reloadWidgets":
      let kinds = args?["kinds"] as? [String]
      reloadWidgets(kinds: kinds)
      result(nil)
    case "takeRoute":
      if let route = pendingWidgetRoute {
        pendingWidgetRoute = nil
        defaults.removeObject(forKey: "booklynn_widget_route")
        result(route)
        return
      }
      let route = defaults.string(forKey: "booklynn_widget_route")
      defaults.removeObject(forKey: "booklynn_widget_route")
      result(route)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: - booklynn/widget_playback

  private func handleWidgetPlayback(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "take":
      result(BooklynnWidgetGroup.takePlaybackCommands())
    case "state":
      guard let args = call.arguments as? [String: Any],
            let json = args["json"] as? String,
            let data = json.data(using: .utf8),
            let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        result(nil)
        return
      }
      let authToken = args["authToken"] as? String
      let route = (obj["route"] as? String) ?? ""
      let title = (obj["title"] as? String) ?? ""
      let subtitle = (obj["subtitle"] as? String) ?? ""
      let cover = (obj["cover"] as? String) ?? ""
      let playing = (obj["playing"] as? Bool) ?? false
      let speed = (obj["speed"] as? String) ?? ""
      let positionMs = (obj["positionMs"] as? NSNumber)?.intValue
      let durationMs = (obj["durationMs"] as? NSNumber)?.intValue

      widgetIOQueue.async { [weak self] in
        guard let self, let shared = self.widgetDefaults else { return }
        let cachedCover = cover.isEmpty ? "" : (self.cacheCoverImage(source: cover, authToken: authToken) ?? "")
        shared.set(true, forKey: "signed_in")
        if !route.isEmpty { shared.set(route, forKey: "now_playing_route") }
        if !title.isEmpty { shared.set(title, forKey: "now_playing_title") }
        shared.set(subtitle, forKey: "now_playing_subtitle")
        if !subtitle.isEmpty { shared.set(subtitle, forKey: "now_playing_author") }
        if cover.isEmpty || !cachedCover.isEmpty {
          shared.set(cachedCover, forKey: "now_playing_cover")
        }
        shared.set(playing, forKey: "is_playing")
        if !speed.isEmpty { shared.set(speed, forKey: "now_playing_speed") }
        if let positionMs { shared.set(positionMs, forKey: "position_ms") }
        if let durationMs { shared.set(durationMs, forKey: "duration_ms") }
        DispatchQueue.main.async {
          BooklynnWidgetGroup.reloadAudioWidgets()
        }
      }
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func clearSharedWidgetState() {
    pendingWidgetRoute = nil
    readerCacheLock.lock()
    pendingReaderCacheJobs.removeAll()
    readerCacheLock.unlock()
    BooklynnReaderCache.removeAllCaches()
    if let shared = widgetDefaults {
      let keys = [
        "now_playing_title",
        "now_playing_author",
        "now_playing_subtitle",
        "now_playing_cover",
        "now_playing_route",
        "now_playing_speed",
        "audiobook_id",
        "is_playing",
        "position_ms",
        "duration_ms",
        "listening_catalog",
        "reader_browsing",
        "reader_book_id",
        "reader_file_id",
        "reader_title",
        "reader_format",
        "reader_text",
        "reader_page_image",
        "reader_page",
        "reader_total_pages",
        "reader_progress",
        "reader_updated_at_ms",
        "reader_downloaded",
        "reader_shelf_page",
        "reader_font_size",
        "reader_cover",
        "reader_route",
        "reader_catalog",
        "widget_reader_positions",
        "widget_reader_cache_ids",
        "reading_streak",
        "streak_checked_in_today",
        "streak_synced_date",
        "reading_check_in_dates",
        "reading_frozen_dates",
        "latest_transcript",
        "widget_hide_transcript_previews",
        "widget_playback_commands",
        "widget_account_id",
        "widget_snapshot_theme",
        "now_playing_narrator",
        "now_playing_speed_value",
        "now_playing_chapter_title",
        "now_playing_chapter_number",
        "now_playing_chapter_count",
        "now_playing_buffering",
        "now_playing_error",
        "skip_backward_ms",
        "skip_forward_ms",
        "reading_longest_streak",
        "streak_last_active_date",
        "streak_total_active_days",
        "reader_char_offset",
        "calendar_year",
        "calendar_month",
        "calendar_selected_date",
        "widget_snapshot_now_playing",
        "widget_snapshot_shelf",
        "widget_snapshot_reader",
        "widget_snapshot_streak",
        "widget_snapshot_voice",
        "widget_snapshot_today",
        "widget_snapshot_goals",
        "widget_snapshot_calendar",
        "widget_snapshot_bookshelf",
      ]
      for key in keys {
        shared.removeObject(forKey: key)
      }
      for page in 1...4 {
        shared.removeObject(forKey: "pages_read_week_\(page)")
      }
      for i in 0..<3 {
        shared.removeObject(forKey: "shelf_\(i)_id")
        shared.removeObject(forKey: "shelf_\(i)_title")
        shared.removeObject(forKey: "shelf_\(i)_cover")
        shared.removeObject(forKey: "shelf_\(i)_route")
      }
      shared.set(false, forKey: "signed_in")
      shared.synchronize()
    }
    if let container = BooklynnWidgetGroup.containerURL {
      try? FileManager.default.removeItem(at: container.appendingPathComponent("widget_covers", isDirectory: true))
      try? FileManager.default.removeItem(at: container.appendingPathComponent("widget_reader_pages", isDirectory: true))
      try? FileManager.default.removeItem(at: container.appendingPathComponent("widget_bookshelves", isDirectory: true))
    }
    reloadWidgets(kinds: nil)
  }

  private func updateSharedCatalogs(owner: String, pdfsJson: String, listeningJson: String, authToken: String?) {
    widgetIOQueue.async { [weak self] in
      guard let self, self.currentAccountId() == owner, let shared = self.widgetDefaults else { return }
      shared.set(owner, forKey: "widget_account_id")
      shared.set(true, forKey: "signed_in")

      if let listenData = listeningJson.data(using: .utf8),
         let rawListen = try? JSONSerialization.jsonObject(with: listenData) as? [[String: Any]] {
        var resolvedListen: [[String: Any]] = []
        for (idx, item) in rawListen.prefix(8).enumerated() {
          var updated = item
          let rawCover = (item["cover"] as? String) ?? ""
          let cachedCover = rawCover.isEmpty ? "" : (self.cacheCoverImage(source: rawCover, authToken: authToken) ?? "")
          guard self.currentAccountId() == owner else { return }
          updated["cover"] = cachedCover
          if (updated["id"] as? String)?.isEmpty != false {
            updated["id"] = "shelf_\(idx)"
          }
          resolvedListen.append(updated)
          if idx < 3 {
            shared.set(updated["id"] as? String ?? "", forKey: "shelf_\(idx)_id")
            shared.set(updated["title"] as? String ?? "", forKey: "shelf_\(idx)_title")
            shared.set(cachedCover, forKey: "shelf_\(idx)_cover")
            shared.set(updated["route"] as? String ?? "", forKey: "shelf_\(idx)_route")
          }
        }
        if rawListen.count < 3 {
          for idx in rawListen.count..<3 {
            shared.removeObject(forKey: "shelf_\(idx)_id")
            shared.removeObject(forKey: "shelf_\(idx)_title")
            shared.removeObject(forKey: "shelf_\(idx)_cover")
            shared.removeObject(forKey: "shelf_\(idx)_route")
          }
        }
        if let encoded = try? JSONSerialization.data(withJSONObject: resolvedListen),
           let str = String(data: encoded, encoding: .utf8) {
          shared.set(str, forKey: "listening_catalog")
        }
        if let primary = resolvedListen.first {
          let existingTitle = (shared.string(forKey: "now_playing_title") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
          let existingRoute = (shared.string(forKey: "now_playing_route") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
          let isCurrentlyPlaying = shared.bool(forKey: "is_playing")
          let primaryRoute = (primary["route"] as? String) ?? ""
          let primaryTitle = (primary["title"] as? String) ?? ""
          let primaryAuthor = (primary["author"] as? String) ?? ""
          let primaryCover = (primary["cover"] as? String) ?? ""
          let primaryIsPlaying = (primary["isPlaying"] as? Bool) ?? false
          let primaryPos = (primary["positionMs"] as? NSNumber)?.intValue
          let primaryDur = (primary["durationMs"] as? NSNumber)?.intValue
          let existingBase = existingRoute.components(separatedBy: "?").first ?? ""
          let matchesAny = !existingBase.isEmpty && resolvedListen.contains {
            (($0["route"] as? String)?.components(separatedBy: "?").first ?? "") == existingBase
          }
          if existingTitle.isEmpty || existingRoute.isEmpty || (!isCurrentlyPlaying && !matchesAny) || primaryIsPlaying {
            if !primaryTitle.isEmpty { shared.set(primaryTitle, forKey: "now_playing_title") }
            if !primaryAuthor.isEmpty {
              shared.set(primaryAuthor, forKey: "now_playing_author")
              shared.set(primaryAuthor, forKey: "now_playing_subtitle")
            }
            if !primaryCover.isEmpty { shared.set(primaryCover, forKey: "now_playing_cover") }
            if !primaryRoute.isEmpty { shared.set(primaryRoute, forKey: "now_playing_route") }
            if let primaryId = primary["id"] as? String, !primaryId.isEmpty {
              shared.set(primaryId, forKey: "audiobook_id")
            }
            if let primaryPos { shared.set(primaryPos, forKey: "position_ms") }
            if let primaryDur { shared.set(primaryDur, forKey: "duration_ms") }
            shared.set(primaryIsPlaying, forKey: "is_playing")
          }
        } else if !shared.bool(forKey: "is_playing") {
          for key in ["now_playing_title","now_playing_author","now_playing_cover","now_playing_route",
                      "now_playing_subtitle","audiobook_id","position_ms","duration_ms","widget_snapshot_now_playing"] {
            shared.removeObject(forKey: key)
          }
        }
      }

      if let pdfData = pdfsJson.data(using: .utf8),
         let rawPdfs = try? JSONSerialization.jsonObject(with: pdfData) as? [[String: Any]] {
        var resolvedPdfs: [[String: Any]] = []
        var activeFileIds: Set<String> = []
        for (index, item) in rawPdfs.enumerated() {
          var updated = item
          let rawCover = (item["cover"] as? String) ?? ""
          let cachedCover = rawCover.isEmpty || index >= BooklynnIosBridge.maxReaderCatalogBooks ? "" : (self.cacheCoverImage(source: rawCover, authToken: authToken) ?? "")
          guard self.currentAccountId() == owner else { return }
          updated["cover"] = cachedCover
          let fileId = (updated["fileId"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            ?? (item["id"] as? String)
            ?? ""
          if !fileId.isEmpty {
            activeFileIds.insert(fileId)
            BooklynnReaderCache.markCached(defaults: shared, fileId: fileId)
            updated["fileId"] = fileId
            let format = ((updated["format"] as? String) ?? "PDF").uppercased()
            let localPath = (updated["localPath"] as? String) ?? (updated["path"] as? String) ?? ""
            let downloaded = (item["downloaded"] as? Bool) ?? !localPath.isEmpty
            updated["downloaded"] = downloaded
            var page = max(1, (updated["page"] as? NSNumber)?.intValue ?? 1)
            if format == "EPUB", let total = BooklynnReaderCache.totalPages(fileId: fileId), total > 0,
               let percent = (item["overallProgress"] as? NSNumber)?.doubleValue, percent.isFinite {
              page = 1 + Int((min(100, max(0, percent)) / 100 * Double(total - 1)).rounded())
              updated["page"] = page
              updated["totalPages"] = total
            }
            let incomingUpdatedAtMs = (updated["updatedAtMs"] as? NSNumber)?.int64Value ?? 0
            if let savedWidgetPos = BooklynnReaderCache.savedWidgetPosition(defaults: shared, fileId: fileId),
               let widgetPage = (savedWidgetPos["page"] as? NSNumber)?.intValue,
               widgetPage >= 1 {
              let widgetUpdatedAtMs = (savedWidgetPos["updatedAtMs"] as? NSNumber)?.int64Value ?? 0
              if widgetUpdatedAtMs >= incomingUpdatedAtMs {
                page = widgetPage
                updated["page"] = widgetPage
                updated["updatedAtMs"] = widgetUpdatedAtMs
                if let widgetTotal = (savedWidgetPos["totalPages"] as? NSNumber)?.intValue, widgetTotal > 0 {
                  updated["totalPages"] = widgetTotal
                }
              }
            }
            if format == "PDF", downloaded, !localPath.isEmpty {
              // Full-document extraction is expensive: queue it on the serial
              // reader cache queue instead of blocking catalog publication.
              self.enqueueReaderCache(ReaderCacheJob(
                fileId: fileId,
                localPath: localPath,
                format: format,
                pages: nil,
                spineIndices: nil,
                totalPages: 0,
                currentPage: page,
                owner: owner
              ))
            }
            if let pageText = BooklynnReaderCache.loadPageText(fileId: fileId, page: page),
               !pageText.isEmpty {
              updated["text"] = String(pageText.prefix(400))
            }
            if let cachedTotal = BooklynnReaderCache.totalPages(fileId: fileId),
               cachedTotal > 0,
               ((updated["totalPages"] as? NSNumber)?.intValue ?? 0) == 0 {
              updated["totalPages"] = cachedTotal
            }
          }
          resolvedPdfs.append(updated)
        }

        guard self.currentAccountId() == owner else { return }
        // Evict caches and saved positions for books that left the shelf.
        var positions = BooklynnReaderCache.allWidgetPositions(defaults: shared)
        var positionsChanged = false
        for fileId in Array(positions.keys) where !activeFileIds.contains(fileId) {
          positions.removeValue(forKey: fileId)
          positionsChanged = true
        }
        if positionsChanged,
           let data = try? JSONSerialization.data(withJSONObject: positions),
           let str = String(data: data, encoding: .utf8) {
          shared.set(str, forKey: "widget_reader_positions")
        }

        for fileId in Array(BooklynnReaderCache.cachedFileIds(defaults: shared))
          where !activeFileIds.contains(fileId) {
          BooklynnReaderCache.removeCache(fileId: fileId)
          BooklynnReaderCache.removeCachedFileId(defaults: shared, fileId: fileId)
        }

        let selectedId = shared.string(forKey: "reader_file_id") ?? ""
        if !selectedId.isEmpty && !activeFileIds.contains(selectedId) {
          for key in [
            "reader_file_id", "reader_book_id", "reader_title", "reader_format",
            "reader_route", "reader_text", "reader_page_image", "reader_page",
            "reader_total_pages", "reader_progress", "reader_updated_at_ms",
            "reader_downloaded",
          ] {
            shared.removeObject(forKey: key)
          }
          shared.set(true, forKey: "reader_browsing")
        }
        let shelfPageCount = max(1, (activeFileIds.count + 2) / 3)
        let storedShelfPage = max(1, shared.integer(forKey: "reader_shelf_page"))
        shared.set(min(shelfPageCount, storedShelfPage), forKey: "reader_shelf_page")

        if let encoded = try? JSONSerialization.data(withJSONObject: resolvedPdfs),
           let str = String(data: encoded, encoding: .utf8) {
          shared.set(str, forKey: "reader_catalog")
        }
      }

      shared.synchronize()
      DispatchQueue.main.async {
        self.reloadWidgets(kinds: [
          "AudiobookCompactWidget",
          "AudiobookExpandedWidget",
          "AudiobookNowPlayingWidget",
          "AudiobookShelfWidget",
          "AudiobookWideShelfWidget",
          "ReaderWidget",
        ])
      }
    }
  }

  private func cacheCoverImage(source: String, authToken: String? = nil) -> String? {
    guard !source.isEmpty, let container = BooklynnWidgetGroup.containerURL else { return nil }
    if source.hasPrefix("widget_covers/") {
      let existing = container.appendingPathComponent(source)
      return FileManager.default.fileExists(atPath: existing.path) ? source : nil
    }
    let coversDir = container.appendingPathComponent("widget_covers", isDirectory: true)
    try? FileManager.default.createDirectory(at: coversDir, withIntermediateDirectories: true)

    let digest = SHA256.hash(data: Data(source.utf8))
    let hash = digest.map { String(format: "%02x", $0) }.joined().prefix(24)
    let relativePath = "widget_covers/\(hash).jpg"
    let destURL = container.appendingPathComponent(relativePath)
    if FileManager.default.fileExists(atPath: destURL.path) {
      return relativePath
    }

    var image: UIImage?
    if source.hasPrefix("data:image/"), let comma = source.firstIndex(of: ",") {
      let base64 = String(source[source.index(after: comma)...])
      if let data = Data(base64Encoded: base64, options: .ignoreUnknownCharacters) {
        image = UIImage(data: data)
      }
    } else if source.hasPrefix("http://") || source.hasPrefix("https://"),
              let url = URL(string: source) {
      let semaphore = DispatchSemaphore(value: 0)
      var downloaded: Data?
      var request = URLRequest(url: url)
      request.timeoutInterval = 8
      // Third-party covers must never receive the signed-in reader's credentials.
      if let authToken, !authToken.isEmpty, url.scheme == "https",
         url.host?.lowercased() == "accomplished-clarity-production-b8bf7f4b.up.railway.app",
         (url.port ?? 443) == 443, url.path.hasPrefix("/api/") {
        request.setValue("Bearer \(authToken)", forHTTPHeaderField: "Authorization")
      }
      URLSession.shared.dataTask(with: request) { data, _, _ in
        if let data, data.count <= 5 * 1024 * 1024 {
          downloaded = data
        }
        semaphore.signal()
      }.resume()
      _ = semaphore.wait(timeout: .now() + 8.5)
      if let downloaded {
        image = UIImage(data: downloaded)
      }
    } else {
      let localPath = source.hasPrefix("file://") ? (URL(string: source)?.path ?? source) : source
      if FileManager.default.fileExists(atPath: localPath) {
        image = UIImage(contentsOfFile: localPath)
      }
    }

    guard let sourceImage = image else { return nil }
    let maxDimension: CGFloat = 240
    let scale = min(1.0, maxDimension / max(sourceImage.size.width, sourceImage.size.height))
    let targetSize = CGSize(
      width: max(1, (sourceImage.size.width * scale).rounded()),
      height: max(1, (sourceImage.size.height * scale).rounded())
    )
    let renderer = UIGraphicsImageRenderer(size: targetSize)
    let resized = renderer.image { _ in
      sourceImage.draw(in: CGRect(origin: .zero, size: targetSize))
    }
    guard let jpeg = resized.jpegData(compressionQuality: 0.82) else { return nil }
    do {
      try jpeg.write(to: destURL, options: .atomic)
      return relativePath
    } catch {
      return nil
    }
  }

  private func enqueueReaderCache(_ job: ReaderCacheJob) {
    readerCacheLock.lock()
    if let index = pendingReaderCacheJobs.firstIndex(where: { $0.fileId == job.fileId }) {
      pendingReaderCacheJobs[index] = job
    } else {
      pendingReaderCacheJobs.append(job)
    }
    let shouldStart = !isDrainingReaderCache
    if shouldStart { isDrainingReaderCache = true }
    readerCacheLock.unlock()
    if shouldStart { drainReaderCacheQueue() }
  }

  private func drainReaderCacheQueue() {
    readerCacheLock.lock()
    guard let job = pendingReaderCacheJobs.first else {
      isDrainingReaderCache = false
      readerCacheLock.unlock()
      return
    }
    pendingReaderCacheJobs.removeFirst()
    readerCacheLock.unlock()

    readerCacheQueue.async { [weak self] in
      guard let self else { return }
      self.performReaderCache(job)
      self.readerCacheLock.lock()
      let hasMore = !self.pendingReaderCacheJobs.isEmpty
      if !hasMore { self.isDrainingReaderCache = false }
      self.readerCacheLock.unlock()
      if hasMore { self.drainReaderCacheQueue() }
    }
  }

  private func performReaderCache(_ job: ReaderCacheJob) {
    guard currentAccountId() == job.owner, widgetDefaults?.string(forKey: "widget_account_id") == job.owner else { return }
    if let pages = job.pages, !pages.isEmpty {
      cacheSuppliedReaderPages(
        owner: job.owner,
        fileId: job.fileId,
        pages: pages,
        spineIndices: job.spineIndices,
        totalPages: max(job.totalPages, pages.count),
        currentPage: job.currentPage
      )
    } else if job.format == "PDF", let localPath = job.localPath, !localPath.isEmpty {
      cachePdfReaderPages(owner: job.owner, fileId: job.fileId, localPath: localPath, currentPage: job.currentPage)
    } else {
      return
    }

    guard currentAccountId() == job.owner, let shared = widgetDefaults,
          shared.string(forKey: "widget_account_id") == job.owner else { return }
    if shared.string(forKey: "reader_file_id") == job.fileId {
      shared.set(true, forKey: "reader_downloaded")
    }
    shared.synchronize()
    DispatchQueue.main.async { [weak self] in
      self?.reloadWidgets(kinds: ["ReaderWidget"])
    }
  }

  private func readerSourceKey(for url: URL) -> String {
    let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
    let size = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
    let modified = (attrs?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
    return "\(url.path)|\(size)|\(Int64(modified * 1000.0))"
  }

  private func cacheSuppliedReaderPages(
    owner: String,
    fileId: String,
    pages: [String: String],
    spineIndices: [String: NSNumber]? = nil,
    totalPages: Int,
    currentPage: Int
  ) {
    guard let dir = BooklynnReaderCache.cacheDirectoryURL(fileId: fileId) else { return }
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

    var spines: [String: Int] = [:]
    for (key, value) in spineIndices ?? [:] {
      spines[key] = value.intValue
    }
    var writtenPages: Set<Int> = []
    for (key, text) in pages where !text.isEmpty {
      guard widgetDefaults?.string(forKey: "widget_account_id") == owner else { return }
      guard let page = Int(key), page >= 1 else { continue }
      BooklynnReaderCache.writePageText(fileId: fileId, page: page, text: text)
      writtenPages.insert(page)
    }
    guard widgetDefaults?.string(forKey: "widget_account_id") == owner else { return }
    let images = (BooklynnReaderCache.metadata(fileId: fileId)?["images"] as? [String: String]) ?? [:]
    BooklynnReaderCache.writeMetadata(
      fileId: fileId,
      format: "EPUB",
      totalPages: totalPages,
      spineIndices: spines,
      images: images,
      cachedPageCount: writtenPages.count
    )
    BooklynnReaderCache.prunePageTextFiles(fileId: fileId, validPages: writtenPages)
    if let shared = widgetDefaults {
      BooklynnReaderCache.markCached(defaults: shared, fileId: fileId)
    }

    if let shared = widgetDefaults,
       shared.string(forKey: "reader_file_id") == fileId,
       shared.integer(forKey: "reader_page") == currentPage,
       let pageText = BooklynnReaderCache.loadPageText(fileId: fileId, page: max(1, currentPage)),
       !pageText.isEmpty {
      shared.set(pageText, forKey: "reader_text")
      shared.removeObject(forKey: "reader_page_image")
    }
  }

  private func cachePdfReaderPages(owner: String, fileId: String, localPath: String, currentPage: Int) {
    var folderRoot: URL?
    var accessing = false
    let fileURL: URL
    if localPath.hasPrefix("ios-folder://"),
       let resolved = resolveIosFolderFile(uri: localPath) {
      fileURL = resolved.url
      folderRoot = resolved.root
      accessing = resolved.accessing
    } else if localPath.hasPrefix("file://"), let parsed = URL(string: localPath) {
      fileURL = parsed
    } else {
      fileURL = URL(fileURLWithPath: localPath)
    }
    defer {
      if accessing { folderRoot?.stopAccessingSecurityScopedResource() }
    }

    guard FileManager.default.fileExists(atPath: fileURL.path),
          let doc = PDFDocument(url: fileURL),
          doc.pageCount > 0,
          let container = BooklynnWidgetGroup.containerURL,
          let dir = BooklynnReaderCache.cacheDirectoryURL(fileId: fileId) else {
      return
    }
    let sourceKey = readerSourceKey(for: fileURL)
    if BooklynnReaderCache.hasCompleteCache(
      fileId: fileId,
      totalPages: doc.pageCount,
      sourceKey: sourceKey
    ) {
      return
    }
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

    let clampedCurrent = min(doc.pageCount, max(1, currentPage))
    var images: [String: String] = [:]
    var writtenPages: Set<Int> = []

    for pageNum in 1...doc.pageCount {
      guard widgetDefaults?.string(forKey: "widget_account_id") == owner else { return }
      guard let page = doc.page(at: pageNum - 1) else { continue }
      let cleaned = (page.string ?? "")
        .replacingOccurrences(of: "[ \\t]*[\\r\\n]+[ \\t]*", with: " ", options: .regularExpression)
        .replacingOccurrences(of: "[ \\t]{2,}", with: " ", options: .regularExpression)
        .trimmingCharacters(in: .whitespacesAndNewlines)
      let hasReadableText = cleaned.unicodeScalars.contains { CharacterSet.alphanumerics.contains($0) }
      if hasReadableText {
        BooklynnReaderCache.writePageText(fileId: fileId, page: pageNum, text: cleaned)
        writtenPages.insert(pageNum)
        continue
      }

      let relImage = BooklynnReaderCache.imageRelativePath(fileId: fileId, page: pageNum)
      let imgURL = container.appendingPathComponent(relImage)
      if !FileManager.default.fileExists(atPath: imgURL.path) {
        let bounds = page.bounds(for: .mediaBox)
        let ratio = bounds.width > 0 ? (bounds.height / bounds.width) : 1.4
        let targetW: CGFloat = 460
        let targetH = max(120, min(800, (targetW * ratio).rounded()))
        let thumb = page.thumbnail(of: CGSize(width: targetW, height: targetH), for: .mediaBox)
        if let jpeg = thumb.jpegData(compressionQuality: 0.78) {
          try? jpeg.write(to: imgURL, options: .atomic)
        }
      }
      if FileManager.default.fileExists(atPath: imgURL.path) {
        images["\(pageNum)"] = relImage
        writtenPages.insert(pageNum)
      }
    }

    guard widgetDefaults?.string(forKey: "widget_account_id") == owner else { return }
    BooklynnReaderCache.writeMetadata(
      fileId: fileId,
      format: "PDF",
      totalPages: doc.pageCount,
      sourceKey: sourceKey,
      spineIndices: [:],
      images: images,
      cachedPageCount: writtenPages.count
    )
    BooklynnReaderCache.prunePageTextFiles(fileId: fileId, validPages: writtenPages)
    if let urls = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
      for url in urls where url.pathExtension == "jpg" {
        let stem = url.deletingPathExtension().lastPathComponent
        guard let page = Int(String(stem.dropFirst(5))), images["\(page)"] != nil else {
          try? FileManager.default.removeItem(at: url)
          continue
        }
      }
    }
    if let shared = widgetDefaults {
      BooklynnReaderCache.markCached(defaults: shared, fileId: fileId)
    }

    if let shared = widgetDefaults,
       shared.string(forKey: "reader_file_id") == fileId, shared.integer(forKey: "reader_page") == clampedCurrent {
      if let pageText = BooklynnReaderCache.loadPageText(fileId: fileId, page: clampedCurrent), !pageText.isEmpty {
        shared.set(pageText, forKey: "reader_text")
        shared.removeObject(forKey: "reader_page_image")
      } else if let relImage = images["\(clampedCurrent)"] {
        shared.set("", forKey: "reader_text")
        shared.set(relImage, forKey: "reader_page_image")
      }
    }
  }

  private func reloadWidgets(kinds: [String]?) {
    if #available(iOS 14.0, *) {
      DispatchQueue.main.async {
        if let kinds, !kinds.isEmpty {
          for kind in kinds {
            WidgetCenter.shared.reloadTimelines(ofKind: kind)
          }
        } else {
          WidgetCenter.shared.reloadAllTimelines()
        }
      }
    }
  }

  private func extractAudioMetadata(path: String, result: @escaping FlutterResult) {
    DispatchQueue.global(qos: .userInitiated).async {
      var resolvedFolderURL: URL?
      var accessing = false
      let assetURL: URL
      if path.hasPrefix("ios-folder://") {
        guard let resolved = self.resolveIosFolderFile(uri: path) else {
          DispatchQueue.main.async { result(nil) }
          return
        }
        assetURL = resolved.url
        resolvedFolderURL = resolved.root
        accessing = resolved.accessing
      } else if path.contains("://") {
        guard let url = URL(string: path) else {
          DispatchQueue.main.async { result(nil) }
          return
        }
        assetURL = url
      } else {
        assetURL = URL(fileURLWithPath: path)
      }
      defer {
        if accessing {
          resolvedFolderURL?.stopAccessingSecurityScopedResource()
        }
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
    let sourceLabel = (args?["source"] as? String) ?? "Booklynn narration"
    let subtitle = (args?["subtitle"] as? String) ?? ""
    let speed = (args?["speed"] as? NSNumber)?.doubleValue ?? 1.0
    let positionMs = (args?["position"] as? NSNumber)?.doubleValue ?? 0
    let durationMs = (args?["duration"] as? NSNumber)?.doubleValue ?? 0

    var info: [String: Any] = [
      MPMediaItemPropertyTitle: title,
      MPMediaItemPropertyArtist: sourceLabel,
      MPMediaItemPropertyAlbumTitle: subtitle,
      MPNowPlayingInfoPropertyPlaybackRate: playing ? speed : 0.0,
      MPNowPlayingInfoPropertyDefaultPlaybackRate: speed,
    ]
    if durationMs > 0 {
      info[MPMediaItemPropertyPlaybackDuration] = durationMs / 1000.0
      info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = positionMs / 1000.0
    }
    let cover = args?["artwork"] as? String
    if speechCover != cover {
      speechCover = cover
      speechArtwork = nil
      if let cover, !cover.isEmpty {
        let owner = currentAccountId()
        widgetIOQueue.async { [weak self] in
          guard let self, let path = self.cacheCoverImage(source: cover),
                let url = BooklynnWidgetGroup.coverFileURL(relativePath: path),
                let image = UIImage(contentsOfFile: url.path) else { return }
          DispatchQueue.main.async {
            guard self.speechMediaActive, self.speechCover == cover, self.currentAccountId() == owner else { return }
            let artwork = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
            self.speechArtwork = artwork
            var current = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
            current[MPMediaItemPropertyArtwork] = artwork
            MPNowPlayingInfoCenter.default().nowPlayingInfo = current
          }
        }
      }
    }
    if let speechArtwork { info[MPMediaItemPropertyArtwork] = speechArtwork }
    MPNowPlayingInfoCenter.default().nowPlayingInfo = info
  }

  private func stopNowPlaying() {
    guard speechMediaActive else { return }
    speechMediaActive = false
    speechCover = nil
    speechArtwork = nil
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

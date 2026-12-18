import CoreFoundation
import Foundation
import WidgetKit
#if canImport(AppIntents)
import AppIntents
#endif

enum BooklynnWidgetGroup {
  static let appGroupId = "group.com.readingsanctuary.audiobooks"
  static let audioCommandNotification = Notification.Name("BooklynnWidgetAudioCommand")
  static let darwinAudioCommandName = "com.booklynn.app.widget.audioCommand" as CFString
  static let readerPositionNotification = Notification.Name("BooklynnWidgetReaderPosition")
  static let darwinReaderPositionName = "com.booklynn.app.widget.readerPosition" as CFString
  private static let commandLock = NSLock()

  static var defaults: UserDefaults? {
    UserDefaults(suiteName: appGroupId) ?? UserDefaults.standard
  }

  static var containerURL: URL? {
    FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupId)
  }

  static var isSignedIn: Bool {
    guard let d = defaults else { return true }
    if d.object(forKey: "signed_in") != nil {
      return d.bool(forKey: "signed_in")
    }
    return true
  }

  static func enqueuePlaybackCommand(route: String, command: String) {
    guard let defaults else { return }
    commandLock.lock()
    defer { commandLock.unlock() }
    var queue: [[String: String]] = []
    if let raw = defaults.string(forKey: "widget_playback_commands"),
       let data = raw.data(using: .utf8),
       let decoded = try? JSONSerialization.jsonObject(with: data) as? [[String: String]] {
      queue = decoded
    }
    if queue.count >= 12 {
      queue.removeFirst(queue.count - 11)
    }
    queue.append(["route": route, "command": command])
    if let encoded = try? JSONSerialization.data(withJSONObject: queue),
       let str = String(data: encoded, encoding: .utf8) {
      defaults.set(str, forKey: "widget_playback_commands")
      defaults.synchronize()
    }
  }

  static func takePlaybackCommands() -> [[String: String]] {
    guard let defaults else { return [] }
    commandLock.lock()
    defer { commandLock.unlock() }
    guard let raw = defaults.string(forKey: "widget_playback_commands"),
          let data = raw.data(using: .utf8),
          let decoded = try? JSONSerialization.jsonObject(with: data) as? [[String: String]] else {
      return []
    }
    defaults.removeObject(forKey: "widget_playback_commands")
    defaults.synchronize()
    return decoded
  }

  static func coverFileURL(relativePath: String?) -> URL? {
    guard let relativePath, !relativePath.isEmpty, let containerURL else {
      return nil
    }
    if relativePath.hasPrefix("/") {
      let url = URL(fileURLWithPath: relativePath)
      return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
    let url = containerURL.appendingPathComponent(relativePath)
    return FileManager.default.fileExists(atPath: url.path) ? url : nil
  }

  static func reloadAudioWidgets() {
    if #available(iOS 14.0, *) {
      for kind in [
        "AudiobookNowPlayingWidget",
        "AudiobookShelfWidget",
      ] {
        WidgetCenter.shared.reloadTimelines(ofKind: kind)
      }
    }
  }

  static func reloadReaderWidget() {
    if #available(iOS 14.0, *) {
      WidgetCenter.shared.reloadTimelines(ofKind: "ReaderWidget")
    }
  }
}

#if canImport(AppIntents)
@available(iOS 17.0, *)
struct BooklynnAudioControlIntent: AudioPlaybackIntent {
  static var title: LocalizedStringResource = "Control Booklynn Audiobook"
  static var description = IntentDescription("Play, pause, or skip in your current Booklynn audiobook.")

  @Parameter(title: "Route")
  var route: String

  @Parameter(title: "Command")
  var command: String

  @Parameter(title: "Title")
  var bookTitle: String

  @Parameter(title: "Author")
  var bookAuthor: String

  init() {
    self.route = ""
    self.command = "toggle"
    self.bookTitle = ""
    self.bookAuthor = ""
  }

  init(route: String, command: String, bookTitle: String = "", bookAuthor: String = "") {
    self.route = route
    self.command = command
    self.bookTitle = bookTitle
    self.bookAuthor = bookAuthor
  }

  func perform() async throws -> some IntentResult {
    guard let defaults = BooklynnWidgetGroup.defaults, BooklynnWidgetGroup.isSignedIn else {
      return .result()
    }
    let allowedCommands: Set<String> = ["toggle", "rewind", "forward"]
    guard allowedCommands.contains(command),
          route.hasPrefix("/audiobooks/") || route.hasPrefix("/listen/") else {
      return .result()
    }

    BooklynnWidgetGroup.enqueuePlaybackCommand(route: route, command: command)

    let currentRoute = defaults.string(forKey: "now_playing_route") ?? ""
    if command == "toggle" {
      if currentRoute.components(separatedBy: "?").first == route.components(separatedBy: "?").first && !currentRoute.isEmpty {
        let wasPlaying = defaults.bool(forKey: "is_playing")
        defaults.set(!wasPlaying, forKey: "is_playing")
      } else {
        defaults.set(route, forKey: "now_playing_route")
        if !bookTitle.isEmpty {
          defaults.set(bookTitle, forKey: "now_playing_title")
        }
        if !bookAuthor.isEmpty {
          defaults.set(bookAuthor, forKey: "now_playing_author")
          defaults.set(bookAuthor, forKey: "now_playing_subtitle")
        }
        defaults.set(true, forKey: "is_playing")
      }
    } else if command == "rewind" || command == "forward" {
      let currentPos = max(0, defaults.integer(forKey: "position_ms"))
      let duration = max(0, defaults.integer(forKey: "duration_ms"))
      let delta = command == "forward" ? 30_000 : -15_000
      var nextPos = max(0, currentPos + delta)
      if duration > 0 {
        nextPos = min(duration, nextPos)
      }
      defaults.set(nextPos, forKey: "position_ms")
    }

    defaults.synchronize()
    NotificationCenter.default.post(name: BooklynnWidgetGroup.audioCommandNotification, object: nil)
    CFNotificationCenterPostNotification(
      CFNotificationCenterGetDarwinNotifyCenter(),
      CFNotificationName(BooklynnWidgetGroup.darwinAudioCommandName),
      nil,
      nil,
      true
    )
    BooklynnWidgetGroup.reloadAudioWidgets()
    return .result()
  }
}

@available(iOS 17.0, *)
struct BooklynnReaderBrowseShelfIntent: AppIntent {
  static var title: LocalizedStringResource = "Toggle Reader Shelf"

  @Parameter(title: "Browse")
  var browse: Bool

  init() {
    self.browse = true
  }

  init(browse: Bool) {
    self.browse = browse
  }

  func perform() async throws -> some IntentResult {
    guard let defaults = BooklynnWidgetGroup.defaults, BooklynnWidgetGroup.isSignedIn else {
      return .result()
    }
    defaults.set(browse, forKey: "reader_browsing")
    defaults.synchronize()
    BooklynnWidgetGroup.reloadReaderWidget()
    return .result()
  }
}

@available(iOS 17.0, *)
struct BooklynnReaderShelfPageIntent: AppIntent {
  static var title: LocalizedStringResource = "Page Reader Shelf"

  @Parameter(title: "Step")
  var step: Int

  @Parameter(title: "Books Per Page")
  var pageSize: Int

  init() {
    self.step = 1
    self.pageSize = 3
  }

  init(step: Int, pageSize: Int) {
    self.step = step
    self.pageSize = max(1, pageSize)
  }

  func perform() async throws -> some IntentResult {
    guard let defaults = BooklynnWidgetGroup.defaults, BooklynnWidgetGroup.isSignedIn else {
      return .result()
    }
    var count = 0
    if let raw = defaults.string(forKey: "reader_catalog"),
       let data = raw.data(using: .utf8),
       let items = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
      count = items.count
    }
    let pageCount = max(1, (count + pageSize - 1) / pageSize)
    let current = max(1, defaults.integer(forKey: "reader_shelf_page"))
    let target = min(pageCount, max(1, current + (step >= 0 ? 1 : -1)))
    defaults.set(target, forKey: "reader_shelf_page")
    defaults.set(true, forKey: "reader_browsing")
    defaults.synchronize()
    BooklynnWidgetGroup.reloadReaderWidget()
    return .result()
  }
}

@available(iOS 17.0, *)
struct BooklynnReaderSelectBookIntent: AppIntent {
  static var title: LocalizedStringResource = "Select Reader Book"

  @Parameter(title: "File ID")
  var fileId: String

  init() {
    self.fileId = ""
  }

  init(fileId: String) {
    self.fileId = fileId
  }

  func perform() async throws -> some IntentResult {
    guard let defaults = BooklynnWidgetGroup.defaults,
          BooklynnWidgetGroup.isSignedIn,
          let raw = defaults.string(forKey: "reader_catalog"),
          let data = raw.data(using: .utf8),
          let items = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
          let match = items.first(where: { ($0["fileId"] as? String) == fileId }) else {
      return .result()
    }

    let bookId = (match["bookId"] as? String) ?? ""
    let title = (match["title"] as? String) ?? "Book"
    let format = ((match["format"] as? String) ?? "PDF").uppercased()
    var route = (match["route"] as? String) ?? ""
    if route.isEmpty && !bookId.isEmpty {
      var components = URLComponents()
      components.path = "/reader/\(bookId)/\(fileId)"
      components.queryItems = [
        URLQueryItem(name: "title", value: title),
        URLQueryItem(name: "format", value: format),
      ]
      route = components.string ?? "/library"
    }
    if route.isEmpty {
      route = "/library"
    }
    let cover = (match["cover"] as? String) ?? ""
    let downloaded = (match["downloaded"] as? Bool)
      ?? !(((match["localPath"] as? String) ?? "").isEmpty)
    let catalogPage = max(1, (match["page"] as? Int) ?? 1)
    let catalogUpdatedAtMs = (match["updatedAtMs"] as? NSNumber)?.int64Value ?? 0
    let savedWidgetPos = BooklynnReaderCache.savedWidgetPosition(defaults: defaults, fileId: fileId)
    let savedPage = (savedWidgetPos?["page"] as? NSNumber)?.intValue ?? 0
    let savedUpdatedAtMs = (savedWidgetPos?["updatedAtMs"] as? NSNumber)?.int64Value ?? 0
    let preferSaved = savedPage >= 1 && savedUpdatedAtMs >= catalogUpdatedAtMs
    let page = preferSaved ? savedPage : catalogPage
    let effectiveUpdatedAtMs = preferSaved ? savedUpdatedAtMs : catalogUpdatedAtMs
    let cachedTotal = BooklynnReaderCache.totalPages(fileId: fileId) ?? 0
    let totalPages = max(cachedTotal, (match["totalPages"] as? Int) ?? 0)
    let progress = totalPages > 0
      ? min(100.0, max(0.0, Double(page) * 100.0 / Double(totalPages)))
      : ((savedWidgetPos?["progress"] as? NSNumber)?.doubleValue ?? 0.0)
    let snippet = (match["text"] as? String) ?? ""

    defaults.set(false, forKey: "reader_browsing")
    defaults.set(bookId, forKey: "reader_book_id")
    defaults.set(fileId, forKey: "reader_file_id")
    defaults.set(title, forKey: "reader_title")
    defaults.set(format, forKey: "reader_format")
    defaults.set(route, forKey: "reader_route")
    defaults.set(cover, forKey: "reader_cover")
    defaults.set(page, forKey: "reader_page")
    defaults.set(totalPages, forKey: "reader_total_pages")
    defaults.set(progress, forKey: "reader_progress")
    defaults.set(effectiveUpdatedAtMs, forKey: "reader_updated_at_ms")
    defaults.set(downloaded, forKey: "reader_downloaded")

    if !downloaded {
      defaults.set("Download in Booklynn to read here.", forKey: "reader_text")
      defaults.removeObject(forKey: "reader_page_image")
    } else if let pageText = BooklynnReaderCache.loadPageText(fileId: fileId, page: page), !pageText.isEmpty {
      defaults.set(pageText, forKey: "reader_text")
    } else if !snippet.isEmpty {
      defaults.set(snippet, forKey: "reader_text")
    } else {
      defaults.set("Open Booklynn to read \(title).", forKey: "reader_text")
    }
    if let imagePath = BooklynnReaderCache.loadPageImage(fileId: fileId, page: page) {
      defaults.set(imagePath, forKey: "reader_page_image")
    } else {
      defaults.removeObject(forKey: "reader_page_image")
    }

    defaults.synchronize()
    BooklynnWidgetGroup.reloadReaderWidget()
    return .result()
  }
}

@available(iOS 17.0, *)
struct BooklynnReaderTurnIntent: AppIntent {
  static var title: LocalizedStringResource = "Turn Reader Page"

  @Parameter(title: "Step")
  var step: Int

  init() {
    self.step = 1
  }

  init(step: Int) {
    self.step = step
  }

  func perform() async throws -> some IntentResult {
    guard let defaults = BooklynnWidgetGroup.defaults, BooklynnWidgetGroup.isSignedIn else {
      return .result()
    }
    let fileId = defaults.string(forKey: "reader_file_id") ?? ""
    guard !fileId.isEmpty else { return .result() }
    let currentPage = max(1, defaults.integer(forKey: "reader_page"))
    let cachedTotal = BooklynnReaderCache.totalPages(fileId: fileId) ?? 0
    let totalPages = max(cachedTotal, defaults.integer(forKey: "reader_total_pages"))
    let delta = step >= 0 ? 1 : -1
    var targetPage = max(1, currentPage + delta)
    if totalPages > 0 {
      targetPage = min(totalPages, targetPage)
    }

    let cachedText = BooklynnReaderCache.loadPageText(fileId: fileId, page: targetPage)
    let cachedImage = BooklynnReaderCache.loadPageImage(fileId: fileId, page: targetPage)
    guard cachedText != nil || cachedImage != nil else {
      return .result()
    }

    defaults.set(targetPage, forKey: "reader_page")
    if totalPages > 0 {
      defaults.set(totalPages, forKey: "reader_total_pages")
    }
    if let cachedText, !cachedText.isEmpty {
      defaults.set(cachedText, forKey: "reader_text")
    } else if cachedImage != nil {
      defaults.set("", forKey: "reader_text")
    }
    if let cachedImage {
      defaults.set(cachedImage, forKey: "reader_page_image")
    } else {
      defaults.removeObject(forKey: "reader_page_image")
    }

    let format = (defaults.string(forKey: "reader_format") ?? "PDF").uppercased()
    let progress = totalPages > 0
      ? min(100.0, max(0.0, Double(targetPage) * 100.0 / Double(totalPages)))
      : 0.0
    defaults.set(progress, forKey: "reader_progress")
    let spineIndex = BooklynnReaderCache.loadSpineIndex(fileId: fileId, page: targetPage)
    let anchor = cachedText.flatMap { text -> String? in
      let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
      return trimmed.isEmpty ? nil : String(trimmed.prefix(110))
    }
    let nowMs = Int64(Date().timeIntervalSince1970 * 1000.0)
    BooklynnReaderCache.saveWidgetPosition(
      defaults: defaults,
      fileId: fileId,
      page: targetPage,
      totalPages: totalPages,
      format: format,
      spineIndex: spineIndex,
      textAnchor: anchor,
      updatedAtMs: nowMs
    )
    BooklynnReaderCache.updateCatalogEntry(
      defaults: defaults,
      fileId: fileId,
      page: targetPage,
      totalPages: totalPages,
      text: cachedText,
      updatedAtMs: nowMs
    )
    defaults.set(nowMs, forKey: "reader_updated_at_ms")

    defaults.synchronize()
    NotificationCenter.default.post(name: BooklynnWidgetGroup.readerPositionNotification, object: nil)
    CFNotificationCenterPostNotification(
      CFNotificationCenterGetDarwinNotifyCenter(),
      CFNotificationName(BooklynnWidgetGroup.darwinReaderPositionName),
      nil,
      nil,
      true
    )
    BooklynnWidgetGroup.reloadReaderWidget()
    return .result()
  }
}

@available(iOS 17.0, *)
struct BooklynnReaderFontIntent: AppIntent {
  static var title: LocalizedStringResource = "Adjust Reader Font Size"

  @Parameter(title: "Delta")
  var delta: Int

  init() {
    self.delta = 1
  }

  init(delta: Int) {
    self.delta = delta
  }

  func perform() async throws -> some IntentResult {
    guard let defaults = BooklynnWidgetGroup.defaults, BooklynnWidgetGroup.isSignedIn else {
      return .result()
    }
    let saved = defaults.double(forKey: "reader_font_size")
    let current = saved > 0 ? saved : 13.5
    let next = min(19.0, max(11.0, current + (delta >= 0 ? 1.5 : -1.5)))
    defaults.set(next, forKey: "reader_font_size")
    defaults.synchronize()
    BooklynnWidgetGroup.reloadReaderWidget()
    return .result()
  }
}
#endif

enum BooklynnReaderCache {
  private static let cacheRootName = "widget_reader_pages"
  private static let metadataVersion = 2
  private static let cachedFileIdsKey = "widget_reader_cache_ids"

  static func safeKey(for fileId: String) -> String {
    let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
    let mapped = fileId.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
    let joined = String(mapped)
    if joined.count <= 64 { return joined }
    return String(joined.suffix(64))
  }

  static func cacheDirectoryURL(fileId: String) -> URL? {
    guard let base = BooklynnWidgetGroup.containerURL else { return nil }
    return base
      .appendingPathComponent(cacheRootName, isDirectory: true)
      .appendingPathComponent(safeKey(for: fileId), isDirectory: true)
  }

  static func metadataFileURL(fileId: String) -> URL? {
    cacheDirectoryURL(fileId: fileId)?.appendingPathComponent("metadata.json")
  }

  /// Kept as an alias so older callers still compile during migration.
  static func cacheFileURL(fileId: String) -> URL? {
    metadataFileURL(fileId: fileId)
  }

  static func legacyCacheFileURL(fileId: String) -> URL? {
    guard let base = BooklynnWidgetGroup.containerURL else { return nil }
    return base
      .appendingPathComponent(cacheRootName, isDirectory: true)
      .appendingPathComponent("\(safeKey(for: fileId)).json")
  }

  static func pageTextURL(fileId: String, page: Int) -> URL? {
    cacheDirectoryURL(fileId: fileId)?
      .appendingPathComponent("page_\(max(1, page)).txt")
  }

  static func pageImageURL(fileId: String, page: Int) -> URL? {
    cacheDirectoryURL(fileId: fileId)?
      .appendingPathComponent("page_\(max(1, page)).jpg")
  }

  private static func ensureDirectory(fileId: String) {
    guard let dir = cacheDirectoryURL(fileId: fileId) else { return }
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
  }

  private static func loadMetadataObject(fileId: String) -> [String: Any]? {
    guard let url = metadataFileURL(fileId: fileId),
          let data = try? Data(contentsOf: url),
          let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
      return nil
    }
    return obj
  }

  private static func loadLegacyObject(fileId: String) -> [String: Any]? {
    guard let url = legacyCacheFileURL(fileId: fileId),
          let data = try? Data(contentsOf: url),
          let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
      return nil
    }
    return obj
  }

  static func metadata(fileId: String) -> [String: Any]? {
    migrateLegacyCacheIfNeeded(fileId: fileId)
    return loadMetadataObject(fileId: fileId)
  }

  /// Converts the old single-JSON cache into one text file per page plus a
  /// small metadata file. Existing widget positions/images stay valid.
  static func migrateLegacyCacheIfNeeded(fileId: String, format: String? = nil) {
    guard let legacyURL = legacyCacheFileURL(fileId: fileId),
          FileManager.default.fileExists(atPath: legacyURL.path),
          let metadataURL = metadataFileURL(fileId: fileId),
          !FileManager.default.fileExists(atPath: metadataURL.path),
          let legacy = loadLegacyObject(fileId: fileId) else {
      return
    }

    let pages = (legacy["pages"] as? [String: String]) ?? [:]
    let legacySpines = (legacy["spineIndices"] as? [String: NSNumber]) ?? [:]
    let images = (legacy["images"] as? [String: String]) ?? [:]
    var spines: [String: Int] = [:]
    for (key, value) in legacySpines {
      spines[key] = value.intValue
    }

    ensureDirectory(fileId: fileId)
    for (key, text) in pages where !text.isEmpty {
      guard let page = Int(key) else { continue }
      writePageText(fileId: fileId, page: page, text: text)
    }
    writeMetadata(
      fileId: fileId,
      format: (legacy["format"] as? String) ?? format ?? "PDF",
      totalPages: (legacy["totalPages"] as? NSNumber)?.intValue ?? pages.count,
      sourceKey: legacy["sourceKey"] as? String,
      spineIndices: spines,
      images: images,
      cachedPageCount: pages.count
    )
    try? FileManager.default.removeItem(at: legacyURL)
  }

  static func writePageText(fileId: String, page: Int, text: String) {
    ensureDirectory(fileId: fileId)
    guard let url = pageTextURL(fileId: fileId, page: page) else { return }
    try? text.write(to: url, atomically: true, encoding: .utf8)
  }

  static func writeMetadata(
    fileId: String,
    format: String,
    totalPages: Int,
    sourceKey: String? = nil,
    spineIndices: [String: Int] = [:],
    images: [String: String] = [:],
    cachedPageCount: Int? = nil,
    updatedAtMs: Int64? = nil
  ) {
    ensureDirectory(fileId: fileId)
    guard let url = metadataFileURL(fileId: fileId) else { return }
    var payload: [String: Any] = [
      "version": metadataVersion,
      "fileId": fileId,
      "format": format.uppercased(),
      "totalPages": max(0, totalPages),
      "cachedPageCount": max(0, cachedPageCount ?? totalPages),
      "spineIndices": spineIndices,
      "images": images,
      "updatedAtMs": updatedAtMs ?? Int64(Date().timeIntervalSince1970 * 1000.0),
    ]
    if let sourceKey, !sourceKey.isEmpty {
      payload["sourceKey"] = sourceKey
    }
    if let data = try? JSONSerialization.data(withJSONObject: payload) {
      try? data.write(to: url, options: .atomic)
    }
  }

  static func prunePageTextFiles(fileId: String, validPages: Set<Int>) {
    guard let dir = cacheDirectoryURL(fileId: fileId),
          let urls = try? FileManager.default.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: nil
          ) else {
      return
    }
    for url in urls where url.pathExtension == "txt" {
      let stem = url.deletingPathExtension().lastPathComponent
      guard stem.hasPrefix("page_"),
            let page = Int(String(stem.dropFirst(5))),
            validPages.contains(page) else {
        try? FileManager.default.removeItem(at: url)
        continue
      }
    }
  }

  static func removeCache(fileId: String) {
    if let dir = cacheDirectoryURL(fileId: fileId) {
      try? FileManager.default.removeItem(at: dir)
    }
    if let legacy = legacyCacheFileURL(fileId: fileId) {
      try? FileManager.default.removeItem(at: legacy)
    }
    guard let base = BooklynnWidgetGroup.containerURL,
          let urls = try? FileManager.default.contentsOfDirectory(
            at: base.appendingPathComponent(cacheRootName, isDirectory: true),
            includingPropertiesForKeys: nil
          ) else {
      return
    }
    let prefix = "\(safeKey(for: fileId))_p"
    for url in urls where url.lastPathComponent.hasPrefix(prefix) {
      try? FileManager.default.removeItem(at: url)
    }
  }

  /// Used by sign-out so no cached page text or images survive the wipe.
  static func removeAllCaches() {
    guard let base = BooklynnWidgetGroup.containerURL else { return }
    let root = base.appendingPathComponent(cacheRootName, isDirectory: true)
    guard let urls = try? FileManager.default.contentsOfDirectory(
      at: root,
      includingPropertiesForKeys: nil
    ) else {
      return
    }
    for url in urls {
      try? FileManager.default.removeItem(at: url)
    }
  }

  static func totalPages(fileId: String) -> Int? {
    guard let obj = metadata(fileId: fileId) else { return nil }
    return (obj["totalPages"] as? NSNumber)?.intValue
  }

  static func loadPageText(fileId: String, page: Int) -> String? {
    migrateLegacyCacheIfNeeded(fileId: fileId)
    if let url = pageTextURL(fileId: fileId, page: page),
       let text = try? String(contentsOf: url, encoding: .utf8),
       !text.isEmpty {
      return text
    }
    return (loadLegacyObject(fileId: fileId)?["pages"] as? [String: String])?["\(page)"]
  }

  static func loadPageImage(fileId: String, page: Int) -> String? {
    migrateLegacyCacheIfNeeded(fileId: fileId)
    if let images = metadata(fileId: fileId)?["images"] as? [String: String],
       let path = images["\(page)"], !path.isEmpty {
      return path
    }
    return (loadLegacyObject(fileId: fileId)?["images"] as? [String: String])?["\(page)"]
  }

  static func loadSpineIndex(fileId: String, page: Int) -> Int? {
    migrateLegacyCacheIfNeeded(fileId: fileId)
    if let spines = metadata(fileId: fileId)?["spineIndices"] as? [String: NSNumber] {
      return spines["\(page)"]?.intValue
    }
    return (loadLegacyObject(fileId: fileId)?["spineIndices"] as? [String: NSNumber])?["\(page)"]?.intValue
  }

  static func hasAdjacentPages(fileId: String, page: Int) -> Bool {
    func hasContent(_ candidate: Int) -> Bool {
      guard candidate >= 1 else { return false }
      if let url = pageTextURL(fileId: fileId, page: candidate),
         FileManager.default.fileExists(atPath: url.path) {
        return true
      }
      guard let path = loadPageImage(fileId: fileId, page: candidate),
            BooklynnWidgetGroup.coverFileURL(relativePath: path) != nil else {
        return false
      }
      return true
    }
    return hasContent(page + 1) || hasContent(page - 1)
  }

  static func hasCompleteCache(fileId: String, totalPages: Int, sourceKey: String? = nil) -> Bool {
    guard let obj = metadata(fileId: fileId),
          (obj["totalPages"] as? NSNumber)?.intValue == totalPages else {
      return false
    }
    if let sourceKey, !sourceKey.isEmpty,
       (obj["sourceKey"] as? String) != sourceKey {
      return false
    }
    let cachedCount = (obj["cachedPageCount"] as? NSNumber)?.intValue ?? 0
    return cachedCount >= totalPages
  }

  static func cachedFileIds(defaults: UserDefaults) -> Set<String> {
    guard let raw = defaults.string(forKey: cachedFileIdsKey),
          let data = raw.data(using: .utf8),
          let ids = try? JSONSerialization.jsonObject(with: data) as? [String] else {
      return []
    }
    return Set(ids)
  }

  static func markCached(defaults: UserDefaults, fileId: String) {
    var ids = cachedFileIds(defaults: defaults)
    guard ids.insert(fileId).inserted else { return }
    persistCachedFileIds(ids, defaults: defaults)
  }

  static func removeCachedFileId(defaults: UserDefaults, fileId: String) {
    var ids = cachedFileIds(defaults: defaults)
    guard ids.remove(fileId) != nil else { return }
    persistCachedFileIds(ids, defaults: defaults)
  }

  private static func persistCachedFileIds(_ ids: Set<String>, defaults: UserDefaults) {
    let sorted = ids.sorted()
    if let data = try? JSONSerialization.data(withJSONObject: sorted),
       let str = String(data: data, encoding: .utf8) {
      defaults.set(str, forKey: cachedFileIdsKey)
    }
  }

  static func allWidgetPositions(defaults: UserDefaults) -> [String: [String: Any]] {
    guard let raw = defaults.string(forKey: "widget_reader_positions"),
          let data = raw.data(using: .utf8),
          let all = try? JSONSerialization.jsonObject(with: data) as? [String: [String: Any]] else {
      return [:]
    }
    return all
  }

  static func savedWidgetPosition(defaults: UserDefaults, fileId: String) -> [String: Any]? {
    allWidgetPositions(defaults: defaults)[fileId]
  }

  static func saveWidgetPosition(
    defaults: UserDefaults,
    fileId: String,
    page: Int,
    totalPages: Int,
    format: String,
    spineIndex: Int? = nil,
    textAnchor: String? = nil,
    updatedAtMs: Int64? = nil
  ) {
    var all = allWidgetPositions(defaults: defaults)
    let progress = totalPages > 0
      ? min(100.0, max(0.0, Double(page) * 100.0 / Double(totalPages)))
      : 0.0
    var entry: [String: Any] = [
      "page": page,
      "totalPages": totalPages,
      "progress": progress,
      "format": format,
      "updatedAtMs": updatedAtMs ?? Int64(Date().timeIntervalSince1970 * 1000.0),
    ]
    if let spineIndex {
      entry["spineIndex"] = spineIndex
    }
    if let textAnchor, !textAnchor.isEmpty {
      entry["textAnchor"] = textAnchor
    }
    all[fileId] = entry
    if let data = try? JSONSerialization.data(withJSONObject: all),
       let str = String(data: data, encoding: .utf8) {
      defaults.set(str, forKey: "widget_reader_positions")
    }
  }

  static func updateCatalogEntry(
    defaults: UserDefaults,
    fileId: String,
    page: Int,
    totalPages: Int,
    text: String?,
    updatedAtMs: Int64? = nil
  ) {
    guard let raw = defaults.string(forKey: "reader_catalog"),
          let data = raw.data(using: .utf8),
          var items = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
      return
    }
    var changed = false
    for idx in items.indices where (items[idx]["fileId"] as? String) == fileId {
      items[idx]["page"] = page
      if totalPages > 0 {
        items[idx]["totalPages"] = totalPages
      }
      if let text, !text.isEmpty {
        items[idx]["text"] = String(text.prefix(400))
      }
      if let updatedAtMs {
        items[idx]["updatedAtMs"] = updatedAtMs
      }
      changed = true
    }
    if changed,
       let encoded = try? JSONSerialization.data(withJSONObject: items),
       let str = String(data: encoded, encoding: .utf8) {
      defaults.set(str, forKey: "reader_catalog")
    }
  }
}

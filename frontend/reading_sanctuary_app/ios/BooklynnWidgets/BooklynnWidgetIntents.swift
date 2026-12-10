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
    UserDefaults(suiteName: appGroupId)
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
        "AudiobookCompactWidget",
        "AudiobookExpandedWidget",
        "AudiobookNowPlayingWidget",
        "AudiobookShelfWidget",
        "AudiobookWideShelfWidget",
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
    let catalogPage = max(1, (match["page"] as? Int) ?? 1)
    let catalogUpdatedAtMs = (match["updatedAtMs"] as? NSNumber)?.int64Value ?? 0
    let savedWidgetPos = BooklynnReaderCache.savedWidgetPosition(defaults: defaults, fileId: fileId)
    let savedPage = (savedWidgetPos?["page"] as? NSNumber)?.intValue ?? 0
    let savedUpdatedAtMs = (savedWidgetPos?["updatedAtMs"] as? NSNumber)?.int64Value ?? 0
    let page = (savedPage >= 1 && savedUpdatedAtMs >= catalogUpdatedAtMs)
      ? savedPage
      : catalogPage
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

    if let pageText = BooklynnReaderCache.loadPageText(fileId: fileId, page: page), !pageText.isEmpty {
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
    BooklynnReaderCache.saveWidgetPosition(
      defaults: defaults,
      fileId: fileId,
      page: targetPage,
      totalPages: totalPages,
      format: format,
      spineIndex: spineIndex,
      textAnchor: anchor
    )
    BooklynnReaderCache.updateCatalogEntry(
      defaults: defaults,
      fileId: fileId,
      page: targetPage,
      totalPages: totalPages,
      text: cachedText
    )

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
  static func safeKey(for fileId: String) -> String {
    let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
    let mapped = fileId.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
    let joined = String(mapped)
    if joined.count <= 64 { return joined }
    return String(joined.suffix(64))
  }

  static func cacheFileURL(fileId: String) -> URL? {
    guard let base = BooklynnWidgetGroup.containerURL else { return nil }
    let dir = base.appendingPathComponent("widget_reader_pages", isDirectory: true)
    return dir.appendingPathComponent("\(safeKey(for: fileId)).json")
  }

  private static func loadCacheObject(fileId: String) -> [String: Any]? {
    guard let url = cacheFileURL(fileId: fileId),
          let data = try? Data(contentsOf: url),
          let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
      return nil
    }
    return obj
  }

  static func totalPages(fileId: String) -> Int? {
    guard let obj = loadCacheObject(fileId: fileId) else { return nil }
    return (obj["totalPages"] as? NSNumber)?.intValue
  }

  static func loadPageText(fileId: String, page: Int) -> String? {
    guard let obj = loadCacheObject(fileId: fileId),
          let pages = obj["pages"] as? [String: String] else {
      return nil
    }
    return pages["\(page)"]
  }

  static func loadPageImage(fileId: String, page: Int) -> String? {
    guard let obj = loadCacheObject(fileId: fileId),
          let images = obj["images"] as? [String: String] else {
      return nil
    }
    return images["\(page)"]
  }

  static func loadSpineIndex(fileId: String, page: Int) -> Int? {
    guard let obj = loadCacheObject(fileId: fileId),
          let spines = obj["spineIndices"] as? [String: NSNumber] else {
      return nil
    }
    return spines["\(page)"]?.intValue
  }

  static func hasAdjacentPages(fileId: String, page: Int) -> Bool {
    guard let obj = loadCacheObject(fileId: fileId) else {
      return false
    }
    let pages = (obj["pages"] as? [String: String]) ?? [:]
    let images = (obj["images"] as? [String: String]) ?? [:]
    let hasNext = pages["\(page + 1)"] != nil || images["\(page + 1)"] != nil
    let hasPrev = page > 1 && (pages["\(page - 1)"] != nil || images["\(page - 1)"] != nil)
    return hasNext || hasPrev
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

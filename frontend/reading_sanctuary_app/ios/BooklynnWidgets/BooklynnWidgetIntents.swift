import CoreFoundation
import CoreText
import Foundation
import UIKit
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
  static let snapshotSchemaVersion = 2
  private static let commandLock = NSLock()

  static var defaults: UserDefaults? {
    guard containerURL != nil else { return nil }
    return UserDefaults(suiteName: appGroupId)
  }

  static var containerURL: URL? {
    FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupId)
  }

  static var isSignedIn: Bool {
    guard let d = defaults, d.bool(forKey: "signed_in"),
          let account = d.string(forKey: "widget_account_id") else { return false }
    return !account.isEmpty
  }

  static func safeIdentifier(_ value: String) -> String {
    let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
    let mapped = value.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
    let joined = String(mapped)
    return joined.count <= 80 ? joined : String(joined.suffix(80))
  }

  /// Reads a versioned widget snapshot. Rejects foreign accounts and newer
  /// schema versions so stale background updates can never cross accounts.
  static func snapshotData(kind: String, defaults d: UserDefaults? = nil) -> [String: Any]? {
    guard let defaults = d ?? defaults,
          let raw = defaults.string(forKey: "widget_snapshot_\(kind)"),
          let json = raw.data(using: .utf8),
          let envelope = try? JSONSerialization.jsonObject(with: json) as? [String: Any] else {
      return nil
    }
    let schema = (envelope["schemaVersion"] as? NSNumber)?.intValue ?? 0
    if schema <= 0 || schema > snapshotSchemaVersion { return nil }
    let owner = (envelope["accountId"] as? String) ?? ""
    guard defaults.bool(forKey: "signed_in"), !owner.isEmpty,
          owner == defaults.string(forKey: "widget_account_id"),
          envelope["kind"] as? String == kind, envelope["data"] is [String: Any] else { return nil }
    return envelope
  }

  static func snapshotEnvelope(kind: String, defaults d: UserDefaults? = nil) -> [String: Any]? {
    snapshotData(kind: kind, defaults: d)
  }

  static func snapshotPayload(kind: String, defaults d: UserDefaults? = nil) -> [String: Any]? {
    snapshotData(kind: kind, defaults: d)?["data"] as? [String: Any]
  }

  static func writeSnapshotPayload(
    kind: String,
    payload: [String: Any],
    defaults d: UserDefaults?
  ) {
    guard let defaults = d, defaults.bool(forKey: "signed_in"),
          let owner = defaults.string(forKey: "widget_account_id"), !owner.isEmpty else { return }
    var envelope = snapshotData(kind: kind, defaults: defaults) ?? [
      "schemaVersion": snapshotSchemaVersion,
      "kind": kind,
      "accountId": owner,
      "theme": "light",
      "availability": "ok",
    ]
    envelope["dataVersion"] = Int64(Date().timeIntervalSince1970 * 1000.0)
    envelope["updatedAtMs"] = Int64(Date().timeIntervalSince1970 * 1000.0)
    envelope["data"] = payload
    if let json = try? JSONSerialization.data(withJSONObject: envelope),
       let str = String(data: json, encoding: .utf8) {
      defaults.set(str, forKey: "widget_snapshot_\(kind)")
      defaults.synchronize()
    }
  }

  static func enqueuePlaybackCommand(route: String, command: String, value: String = "") {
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
    queue.append(["route": route, "command": command, "value": value])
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
    reloadWidgets(kinds: [
      "AudiobookNowPlayingWidget",
      "AudiobookShelfWidget",
    ])
  }

  static func reloadReaderWidget() {
    reloadWidgets(kinds: ["ReaderWidget"])
  }

  static func reloadWidgets(kinds: [String]) {
    if #available(iOS 14.0, *) {
      for kind in kinds {
        WidgetCenter.shared.reloadTimelines(ofKind: kind)
      }
    }
  }

  static func reloadAllWidgets() {
    reloadWidgets(kinds: [
      "AudiobookNowPlayingWidget",
      "AudiobookShelfWidget",
      "ReaderWidget",
      "ReadingStreakWidget",
      "TranscriptWidget",
      "TodayActivityWidget",
      "ReadingGoalsWidget",
      "ReadingCalendarWidget",
      "PersonalBookshelfWidget",
    ])
  }
}

// MARK: - Dynamic text pagination (Currently Reading widget)

enum BooklynnReaderLayout {
  static let minFont: CGFloat = 11
  static let maxFont: CGFloat = 22

  static func fontSize(defaults: UserDefaults) -> CGFloat {
    let saved = defaults.double(forKey: "reader_font_size")
    return saved > 0 ? min(maxFont, max(minFont, CGFloat(saved))) : 13.5
  }

  /// Text-area metrics shared by the widget view and the navigation intents.
  static func metrics(family: String) -> CGSize {
    if family == "large" {
      return CGSize(width: 300, height: 268)
    }
    return CGSize(width: 300, height: 64)
  }

  static func screens(text: String, fontSize: CGFloat, size: CGSize) -> [NSRange] {
    let nsText = text as NSString
    if nsText.length == 0 { return [] }
    let font = UIFont(name: "Georgia", size: fontSize)
      ?? UIFont.systemFont(ofSize: fontSize)
    let paragraph = NSMutableParagraphStyle()
    paragraph.lineSpacing = 3.5
    paragraph.lineBreakMode = .byWordWrapping
    let attributed = NSAttributedString(
      string: text,
      attributes: [.font: font, .paragraphStyle: paragraph]
    )
    let framesetter = CTFramesetterCreateWithAttributedString(attributed)
    let path = CGPath(rect: CGRect(origin: .zero, size: size), transform: nil)
    var ranges: [NSRange] = []
    var start = 0
    var guardCount = 0
    while start < nsText.length && guardCount < 20000 {
      guardCount += 1
      let frame = CTFramesetterCreateFrame(
        framesetter,
        CFRange(location: start, length: 0),
        path,
        nil
      )
      let visible = CTFrameGetVisibleStringRange(frame)
      if visible.length <= 0 {
        // Guarantee progress when a single character does not fit.
        let range = NSRange(location: start, length: min(1, nsText.length - start))
        ranges.append(range)
        start = range.location + range.length
        continue
      }
      let range = NSRange(location: visible.location, length: visible.length)
      ranges.append(range)
      let next = visible.location + visible.length
      if next <= start { break }
      start = next
    }
    if ranges.isEmpty {
      return [NSRange(location: 0, length: nsText.length)]
    }
    return ranges
  }

  static func screenIndex(for offset: Int, screens: [NSRange]) -> Int {
    if screens.isEmpty { return 0 }
    let clamped = max(0, offset)
    var found = 0
    for (index, range) in screens.enumerated() {
      if range.location <= clamped { found = index } else { break }
    }
    return found
  }

  static func displayText(text: String, fontSize: CGFloat, size: CGSize, offset: Int) -> String {
    let nsText = text as NSString
    if nsText.length == 0 { return "" }
    let screens = screens(text: text, fontSize: fontSize, size: size)
    guard !screens.isEmpty else { return text }
    let index = screenIndex(for: offset, screens: screens)
    let range = screens[index]
    let safeRange = NSRange(
      location: max(0, min(range.location, nsText.length)),
      length: max(0, min(range.length, max(0, nsText.length - max(0, min(range.location, nsText.length)))))
    )
    return nsText.substring(with: safeRange)
      .trimmingCharacters(in: .whitespacesAndNewlines)
  }
}

// MARK: - App Intents (iOS 17+)

#if canImport(AppIntents)
@available(iOS 17.0, *)
struct BooklynnAudioControlIntent: AudioPlaybackIntent {
  static var title: LocalizedStringResource = "Control Booklynn Audiobook"
  static var description = IntentDescription("Play, pause, skip, change chapters or speed in your Booklynn audiobook.")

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

  private let speedSteps: [Double] = [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0]

  func perform() async throws -> some IntentResult {
    guard let defaults = BooklynnWidgetGroup.defaults, BooklynnWidgetGroup.isSignedIn else {
      return .result()
    }
    let allowedCommands: Set<String> = [
      "toggle", "rewind", "forward", "previousChapter", "nextChapter", "speedUp", "speedDown",
    ]
    guard allowedCommands.contains(command),
          route.hasPrefix("/audiobooks/") || route.hasPrefix("/listen/") else {
      return .result()
    }

    BooklynnWidgetGroup.enqueuePlaybackCommand(route: route, command: command)

    let currentRoute = defaults.string(forKey: "now_playing_route") ?? ""
    let normalizedRoute = route.components(separatedBy: "?").first ?? route
    let normalizedCurrent = currentRoute.components(separatedBy: "?").first ?? currentRoute
    let isCurrent = !currentRoute.isEmpty && normalizedCurrent == normalizedRoute
    var payload = BooklynnWidgetGroup.snapshotPayload(kind: "now_playing", defaults: defaults) ?? [:]

    if command == "toggle" {
      if isCurrent {
        let wasPlaying = defaults.bool(forKey: "is_playing")
        defaults.set(!wasPlaying, forKey: "is_playing")
        payload["isPlaying"] = !wasPlaying
      } else {
        defaults.set(route, forKey: "now_playing_route")
        if !bookTitle.isEmpty {
          defaults.set(bookTitle, forKey: "now_playing_title")
          payload["title"] = bookTitle
        }
        if !bookAuthor.isEmpty {
          defaults.set(bookAuthor, forKey: "now_playing_author")
          defaults.set(bookAuthor, forKey: "now_playing_subtitle")
          payload["author"] = bookAuthor
        }
        defaults.set(true, forKey: "is_playing")
        payload["isPlaying"] = true
      }
    } else if command == "rewind" || command == "forward" {
      let currentPos = max(0, defaults.integer(forKey: "position_ms"))
      let duration = max(0, defaults.integer(forKey: "duration_ms"))
      let backMs = max(1000, defaults.integer(forKey: "skip_backward_ms") > 0
        ? defaults.integer(forKey: "skip_backward_ms") : 15_000)
      let fwdMs = max(1000, defaults.integer(forKey: "skip_forward_ms") > 0
        ? defaults.integer(forKey: "skip_forward_ms") : 30_000)
      let delta = command == "forward" ? fwdMs : -backMs
      var nextPos = max(0, currentPos + delta)
      if duration > 0 {
        nextPos = min(duration, nextPos)
      }
      defaults.set(nextPos, forKey: "position_ms")
      payload["positionMs"] = nextPos
      payload["remainingMs"] = max(0, duration - nextPos)
    } else if command == "speedUp" || command == "speedDown" {
      let current = (payload["speedValue"] as? NSNumber)?.doubleValue
        ?? defaults.double(forKey: "now_playing_speed_value")
        ?? 1.0
      var index = 2
      for (idx, value) in speedSteps.enumerated() where abs(value - current) < 0.01 {
        index = idx
        break
      }
      let nextIndex = min(speedSteps.count - 1, max(0, index + (command == "speedUp" ? 1 : -1)))
      let next = speedSteps[nextIndex]
      let label = next == next.rounded() ? "\(Int(next))×" : "\(next)×"
      defaults.set(label, forKey: "now_playing_speed")
      defaults.set(next, forKey: "now_playing_speed_value")
      payload["speed"] = label
      payload["speedValue"] = next
    }
    if payload["speedValue"] == nil {
      payload["speedValue"] = defaults.double(forKey: "now_playing_speed_value")
    }
    defaults.synchronize()
    if !payload.isEmpty {
      BooklynnWidgetGroup.writeSnapshotPayload(
        kind: "now_playing",
        payload: payload,
        defaults: defaults
      )
    }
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
    let changedBook = (defaults.string(forKey: "reader_file_id") ?? "") != fileId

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

    if changedBook {
      defaults.set(0, forKey: "reader_char_offset")
    }
    let savedOffset = (savedWidgetPos?["charOffset"] as? NSNumber)?.intValue ?? 0
    if changedBook || !preferSaved {
      defaults.set(0, forKey: "reader_char_offset")
    } else if savedOffset > 0 {
      defaults.set(savedOffset, forKey: "reader_char_offset")
    }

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

  @Parameter(title: "Family")
  var family: String

  init() {
    self.step = 1
    self.family = "medium"
  }

  init(step: Int, family: String = "medium") {
    self.step = step
    self.family = family
  }

  private func postReaderPositionChange() {
    NotificationCenter.default.post(name: BooklynnWidgetGroup.readerPositionNotification, object: nil)
    CFNotificationCenterPostNotification(
      CFNotificationCenterGetDarwinNotifyCenter(),
      CFNotificationName(BooklynnWidgetGroup.darwinReaderPositionName),
      nil,
      nil,
      true
    )
  }

  func perform() async throws -> some IntentResult {
    guard let defaults = BooklynnWidgetGroup.defaults, BooklynnWidgetGroup.isSignedIn else {
      return .result()
    }
    let fileId = defaults.string(forKey: "reader_file_id") ?? ""
    guard !fileId.isEmpty else { return .result() }
    let direction = step >= 0 ? 1 : -1
    let fontSize = BooklynnReaderLayout.fontSize(defaults: defaults)
    let size = BooklynnReaderLayout.metrics(family: family)
    let cachedTotal = BooklynnReaderCache.totalPages(fileId: fileId) ?? 0
    let totalPages = max(cachedTotal, defaults.integer(forKey: "reader_total_pages"))

    var page = max(1, defaults.integer(forKey: "reader_page"))
    var text = BooklynnReaderCache.loadPageText(fileId: fileId, page: page)
      ?? defaults.string(forKey: "reader_text") ?? ""
    var offset = max(0, defaults.integer(forKey: "reader_char_offset"))
    var screens = BooklynnReaderLayout.screens(text: text, fontSize: fontSize, size: size)
    let currentIndex = BooklynnReaderLayout.screenIndex(for: offset, screens: screens)
    let targetIndex = currentIndex + direction
    var movedPage = false

    if targetIndex >= 0 && targetIndex < screens.count {
      offset = screens[targetIndex].location
      defaults.set(offset, forKey: "reader_char_offset")
    } else {
      // Cross the chunk boundary to the next/previous cached page.
      var candidatePage = page + direction
      var foundPage: Int?
      var foundText: String?
      var foundImage: String?
      var guardCount = 0
      while candidatePage >= 1 && (totalPages == 0 || candidatePage <= totalPages) && guardCount < 6000 {
        guardCount += 1
        let candidateText = BooklynnReaderCache.loadPageText(fileId: fileId, page: candidatePage)
        let candidateImage = BooklynnReaderCache.loadPageImage(fileId: fileId, page: candidatePage)
        if (candidateText?.isEmpty == false) || candidateImage != nil {
          foundPage = candidatePage
          foundText = candidateText
          foundImage = candidateImage
          break
        }
        candidatePage += direction
      }
      guard let targetPage = foundPage else { return .result() }
      page = targetPage
      movedPage = true
      if let foundText, !foundText.isEmpty {
        text = foundText
        if direction > 0 {
          offset = 0
        } else {
          let newScreens = BooklynnReaderLayout.screens(text: foundText, fontSize: fontSize, size: size)
          offset = newScreens.last?.location ?? 0
        }
        defaults.set(text, forKey: "reader_text")
        defaults.removeObject(forKey: "reader_page_image")
      } else {
        text = ""
        offset = 0
        defaults.set("", forKey: "reader_text")
        if let foundImage {
          defaults.set(foundImage, forKey: "reader_page_image")
        }
      }
      defaults.set(page, forKey: "reader_page")
      if totalPages > 0 { defaults.set(totalPages, forKey: "reader_total_pages") }
      defaults.set(offset, forKey: "reader_char_offset")
      screens = BooklynnReaderLayout.screens(text: text, fontSize: fontSize, size: size)
    }

    let format = (defaults.string(forKey: "reader_format") ?? "PDF").uppercased()
    let progress = totalPages > 0
      ? min(100.0, max(0.0, Double(page) * 100.0 / Double(totalPages)))
      : 0.0
    defaults.set(progress, forKey: "reader_progress")
    let spineIndex = BooklynnReaderCache.loadSpineIndex(fileId: fileId, page: page)
    let displayed = BooklynnReaderLayout.displayText(
      text: text,
      fontSize: fontSize,
      size: size,
      offset: offset
    )
    let anchor = displayed.isEmpty ? nil : String(displayed.prefix(110))
    let nowMs = Int64(Date().timeIntervalSince1970 * 1000.0)
    if movedPage || targetIndex >= 0 && targetIndex < screens.count {
      BooklynnReaderCache.saveWidgetPosition(
        defaults: defaults,
        fileId: fileId,
        page: page,
        totalPages: totalPages,
        format: format,
        spineIndex: spineIndex,
        textAnchor: anchor,
        updatedAtMs: nowMs,
        charOffset: offset
      )
      BooklynnReaderCache.updateCatalogEntry(
        defaults: defaults,
        fileId: fileId,
        page: page,
        totalPages: totalPages,
        text: text,
        updatedAtMs: nowMs
      )
      defaults.set(nowMs, forKey: "reader_updated_at_ms")
    }
    defaults.synchronize()
    postReaderPositionChange()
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
    let current = BooklynnReaderLayout.fontSize(defaults: defaults)
    let next = min(
      BooklynnReaderLayout.maxFont,
      max(BooklynnReaderLayout.minFont, current + (delta >= 0 ? 1 : -1))
    )
    defaults.set(Double(next), forKey: "reader_font_size")
    // The stored character offset is the start of the visible screen, so the
    // reflowed screen begins at the same character position.
    defaults.synchronize()
    BooklynnWidgetGroup.reloadReaderWidget()
    return .result()
  }
}

// MARK: - Calendar intents

@available(iOS 17.0, *)
struct BooklynnCalendarNavIntent: AppIntent {
  static var title: LocalizedStringResource = "Change Calendar Month"

  @Parameter(title: "Step")
  var step: Int

  @Parameter(title: "Reset")
  var reset: Bool

  init() {
    self.step = 1
    self.reset = false
  }

  init(step: Int, reset: Bool = false) {
    self.step = step
    self.reset = reset
  }

  func perform() async throws -> some IntentResult {
    guard let defaults = BooklynnWidgetGroup.defaults, BooklynnWidgetGroup.isSignedIn else {
      return .result()
    }
    let cal = Calendar.current
    let now = Date()
    var year = defaults.object(forKey: "calendar_year") != nil
      ? defaults.integer(forKey: "calendar_year")
      : cal.component(.year, from: now)
    var month = defaults.object(forKey: "calendar_month") != nil
      ? defaults.integer(forKey: "calendar_month")
      : cal.component(.month, from: now)
    if reset {
      year = cal.component(.year, from: now)
      month = cal.component(.month, from: now)
    } else {
      month += step >= 0 ? 1 : -1
      if month < 1 {
        month = 12
        year -= 1
      } else if month > 12 {
        month = 1
        year += 1
      }
    }
    let clampedYear = min(3000, max(1900, year))
    defaults.set(clampedYear, forKey: "calendar_year")
    defaults.set(month, forKey: "calendar_month")
    defaults.set("", forKey: "calendar_selected_date")
    defaults.synchronize()
    BooklynnWidgetGroup.reloadWidgets(kinds: ["ReadingCalendarWidget"])
    return .result()
  }
}

@available(iOS 17.0, *)
struct BooklynnCalendarSelectIntent: AppIntent {
  static var title: LocalizedStringResource = "Select Calendar Date"

  @Parameter(title: "Date")
  var date: String

  init() {
    self.date = ""
  }

  init(date: String) {
    self.date = date
  }

  func perform() async throws -> some IntentResult {
    guard let defaults = BooklynnWidgetGroup.defaults, BooklynnWidgetGroup.isSignedIn else {
      return .result()
    }
    let allowed = CharacterSet(charactersIn: "0123456789-")
    guard date.count == 10,
          date.unicodeScalars.allSatisfy({ allowed.contains($0) }),
          date.split(separator: "-").count == 3 else {
      return .result()
    }
    defaults.set(date, forKey: "calendar_selected_date")
    defaults.synchronize()
    BooklynnWidgetGroup.reloadWidgets(kinds: ["ReadingCalendarWidget"])
    return .result()
  }
}

// MARK: - Configuration entities

@available(iOS 17.0, *)
struct BooklynnGoalEntity: AppEntity {
  static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Reading Goal")
  static var defaultQuery = BooklynnGoalQuery()

  var id: String
  var name: String

  init(id: String, name: String) {
    self.id = id
    self.name = name
  }

  var displayRepresentation: DisplayRepresentation {
    DisplayRepresentation(title: "\(name)")
  }
}

@available(iOS 17.0, *)
struct BooklynnGoalQuery: EntityQuery {
  private func goals() -> [BooklynnGoalEntity] {
    guard let defaults = BooklynnWidgetGroup.defaults,
          let payload = BooklynnWidgetGroup.snapshotPayload(kind: "goals", defaults: defaults),
          let items = payload["activeGoals"] as? [[String: Any]] else {
      return []
    }
    var entities = items.compactMap { item -> BooklynnGoalEntity? in
      let id = (item["id"] as? String) ?? ""
      if id.isEmpty { return nil }
      let label = (item["label"] as? String) ?? "Goal"
      return BooklynnGoalEntity(id: id, name: label)
    }
    entities.append(BooklynnGoalEntity(id: "all", name: "All goals"))
    return entities
  }

  func entities(for identifiers: [String]) async throws -> [BooklynnGoalEntity] {
    let all = goals()
    return identifiers.compactMap { id in all.first(where: { $0.id == id }) }
  }

  func suggestedEntities() async throws -> [BooklynnGoalEntity] {
    goals()
  }

  func defaultResult() async -> BooklynnGoalEntity? {
    goals().first
  }
}

@available(iOS 17.0, *)
struct BooklynnGoalConfigurationIntent: WidgetConfigurationIntent {
  static var title: LocalizedStringResource = "Reading Goal"
  static var description = IntentDescription("Choose which reading goal appears in this widget.")

  @Parameter(title: "Goal")
  var goal: BooklynnGoalEntity?

  init() {}
}

@available(iOS 17.0, *)
struct BooklynnShelfEntity: AppEntity {
  static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Bookshelf")
  static var defaultQuery = BooklynnShelfQuery()

  var id: String
  var name: String

  init(id: String, name: String) {
    self.id = id
    self.name = name
  }

  var displayRepresentation: DisplayRepresentation {
    DisplayRepresentation(title: "\(name)")
  }
}

@available(iOS 17.0, *)
struct BooklynnShelfQuery: EntityQuery {
  private func shelves() -> [BooklynnShelfEntity] {
    guard let defaults = BooklynnWidgetGroup.defaults,
          let payload = BooklynnWidgetGroup.snapshotPayload(kind: "bookshelf", defaults: defaults),
          let items = payload["shelves"] as? [[String: Any]] else {
      return []
    }
    return items.compactMap { item in
      let id = (item["id"] as? String) ?? ""
      if id.isEmpty { return nil }
      let name = (item["name"] as? String) ?? "Bookshelf"
      return BooklynnShelfEntity(id: id, name: name)
    }
  }

  func entities(for identifiers: [String]) async throws -> [BooklynnShelfEntity] {
    let all = shelves()
    return identifiers.compactMap { id in all.first(where: { $0.id == id }) }
  }

  func suggestedEntities() async throws -> [BooklynnShelfEntity] {
    shelves()
  }

  func defaultResult() async -> BooklynnShelfEntity? {
    shelves().first
  }
}

@available(iOS 17.0, *)
struct BooklynnShelfConfigurationIntent: WidgetConfigurationIntent {
  static var title: LocalizedStringResource = "Bookshelf"
  static var description = IntentDescription("Choose which Booklynn bookshelf appears in this widget.")

  @Parameter(title: "Bookshelf")
  var shelf: BooklynnShelfEntity?

  init() {}
}
#endif

// MARK: - Reader cache (account isolated)

enum BooklynnReaderCache {
  private static let cacheRootName = "widget_reader_pages"
  private static let metadataVersion = 3
  private static let cachedFileIdsKey = "widget_reader_cache_ids"

  static func safeKey(for fileId: String) -> String {
    let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
    let mapped = fileId.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
    let joined = String(mapped)
    if joined.count <= 64 { return joined }
    return String(joined.suffix(64))
  }

  static func accountSegment(defaults: UserDefaults? = BooklynnWidgetGroup.defaults) -> String {
    let raw = defaults?.string(forKey: "widget_account_id") ?? ""
    if raw.isEmpty { return "default" }
    return safeKey(for: raw)
  }

  static func cacheDirectoryURL(fileId: String, defaults: UserDefaults? = BooklynnWidgetGroup.defaults) -> URL? {
    guard let base = BooklynnWidgetGroup.containerURL else { return nil }
    return base
      .appendingPathComponent(cacheRootName, isDirectory: true)
      .appendingPathComponent(accountSegment(defaults: defaults), isDirectory: true)
      .appendingPathComponent(safeKey(for: fileId), isDirectory: true)
  }

  static func legacyDirectoryURL(fileId: String) -> URL? {
    guard let base = BooklynnWidgetGroup.containerURL else { return nil }
    return base
      .appendingPathComponent(cacheRootName, isDirectory: true)
      .appendingPathComponent(safeKey(for: fileId), isDirectory: true)
  }

  static func metadataFileURL(fileId: String) -> URL? {
    cacheDirectoryURL(fileId: fileId)?.appendingPathComponent("metadata.json")
  }

  static func legacyMetadataFileURL(fileId: String) -> URL? {
    legacyDirectoryURL(fileId: fileId)?.appendingPathComponent("metadata.json")
  }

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

  static func imageRelativePath(fileId: String, page: Int) -> String {
    "\(cacheRootName)/\(accountSegment())/\(safeKey(for: fileId))/page_\(max(1, page)).jpg"
  }

  private static func ensureDirectory(fileId: String) {
    guard let dir = cacheDirectoryURL(fileId: fileId) else { return }
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
  }

  private static func loadMetadataObject(fileId: String) -> [String: Any]? {
    guard let url = metadataFileURL(fileId: fileId),
          let data = try? Data(contentsOf: url),
          let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
      // Fall back to the previous non-account-scoped cache location.
      guard let legacy = legacyMetadataFileURL(fileId: fileId),
            let data = try? Data(contentsOf: legacy),
            let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        return nil
      }
      return obj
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
    if let legacy = legacyDirectoryURL(fileId: fileId) {
      try? FileManager.default.removeItem(at: legacy)
    }
    if let legacy = legacyCacheFileURL(fileId: fileId) {
      try? FileManager.default.removeItem(at: legacy)
    }
  }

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
    if let legacyDir = legacyDirectoryURL(fileId: fileId) {
      let legacyText = legacyDir.appendingPathComponent("page_\(max(1, page)).txt")
      if let text = try? String(contentsOf: legacyText, encoding: .utf8), !text.isEmpty {
        return text
      }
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

  static func hasContent(fileId: String, page: Int) -> Bool {
    if let url = pageTextURL(fileId: fileId, page: page),
       FileManager.default.fileExists(atPath: url.path) {
      return true
    }
    if let path = loadPageImage(fileId: fileId, page: page),
       BooklynnWidgetGroup.coverFileURL(relativePath: path) != nil {
      return true
    }
    return false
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
    updatedAtMs: Int64? = nil,
    charOffset: Int? = nil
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
    if let charOffset {
      entry["charOffset"] = charOffset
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

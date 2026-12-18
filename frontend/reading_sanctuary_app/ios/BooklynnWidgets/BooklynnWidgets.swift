import Foundation
import SwiftUI
import UIKit
import WidgetKit
#if canImport(AppIntents)
import AppIntents
#endif

// MARK: - Shared visual tokens & URLs (matches Android claymorphism theme)

enum WidgetConfig {
  static let appGroup = BooklynnWidgetGroup.appGroupId
  static var defaults: UserDefaults? { BooklynnWidgetGroup.defaults }

  static let inkPrimary = Color(red: 0.145, green: 0.110, blue: 0.259)    // #251C42
  static let inkHeading = Color(red: 0.169, green: 0.137, blue: 0.290)    // #2B234A
  static let inkSecondary = Color(red: 0.318, green: 0.267, blue: 0.435)  // #51446F
  static let inkMuted = Color(red: 0.278, green: 0.243, blue: 0.369)      // #473E5E

  static let peach = Color(red: 1.0, green: 0.620, blue: 0.490)           // #FF9E7D
  static let lilacTrack = Color(red: 0.886, green: 0.851, blue: 0.941)    // #E2D9F0
  static let purpleTop = Color(red: 0.545, green: 0.475, blue: 0.957)     // #8B79F4
  static let purpleMid = Color(red: 0.424, green: 0.361, blue: 0.906)     // #6C5CE7
  static let purpleBottom = Color(red: 0.286, green: 0.216, blue: 0.647)  // #4937A5

  static let warmTop = Color(red: 0.988, green: 0.984, blue: 0.976)       // #FCFBF9
  static let warmMid = Color(red: 0.961, green: 0.945, blue: 0.925)       // #F5F1EC
  static let warmBottom = Color(red: 0.929, green: 0.902, blue: 0.878)    // #EDE6E0

  static let lavenderTop = Color(red: 1.0, green: 0.976, blue: 0.992)     // #FFF9FD
  static let lavenderMid = Color(red: 0.933, green: 0.886, blue: 0.980)   // #EEE2FA
  static let lavenderBottom = Color(red: 0.835, green: 0.784, blue: 0.961)// #D5C8F5

  static let parchmentTop = Color(red: 1.0, green: 0.992, blue: 0.976)    // #FFFDF9
  static let parchmentMid = Color(red: 0.980, green: 0.957, blue: 0.894)  // #FAF4E4
  static let parchmentBottom = Color(red: 0.945, green: 0.906, blue: 0.816)// #F1E7D0

  static let wellTop = Color(red: 0.922, green: 0.898, blue: 0.878)       // #EBE5E0
  static let wellBottom = Color(red: 0.976, green: 0.965, blue: 0.949)    // #F9F6F2

  static let paperTop = Color(red: 0.929, green: 0.902, blue: 0.831)      // #EDE6D4
  static let paperMid = Color(red: 0.976, green: 0.957, blue: 0.898)      // #F9F4E5
  static let paperBottom = Color(red: 1.0, green: 0.984, blue: 0.937)     // #FFFBEF

  static let chipTop = Color.white
  static let chipMid = Color(red: 0.961, green: 0.941, blue: 0.980)       // #F5F0FA
  static let chipBottom = Color(red: 0.894, green: 0.859, blue: 0.941)    // #E4DBF0

  static let peachBadge = Color(red: 1.0, green: 0.918, blue: 0.878)

  static func routeURL(_ route: String) -> URL {
    var components = URLComponents()
    components.scheme = "booklynn"
    components.host = "widget"
    var items = [URLQueryItem(name: "homeWidget", value: "1")]
    if !route.isEmpty {
      items.append(URLQueryItem(name: "route", value: route))
    }
    components.queryItems = items
    return components.url ?? URL(string: "booklynn://widget?homeWidget=1")!
  }
}

// MARK: - Models

struct ShelfBook: Identifiable {
  let id: String
  let title: String
  let author: String
  let cover: String
  let route: String
}

struct ReaderCatalogBook: Identifiable {
  var id: String { fileId }
  let bookId: String
  let fileId: String
  let title: String
  let format: String
  let cover: String
  let route: String
  let page: Int
  let totalPages: Int
  let downloaded: Bool
}

struct BooklynnEntry: TimelineEntry {
  let date: Date
  let signedIn: Bool
  let title: String
  let author: String
  let subtitle: String
  let audiobookId: String
  let cover: String
  let route: String
  let speed: String
  let isPlaying: Bool
  let position: Int
  let duration: Int
  let shelf: [ShelfBook]
  let readerBrowsing: Bool
  let readerBookId: String
  let readerFileId: String
  let readerTitle: String
  let readerFormat: String
  let readerText: String
  let readerPageImage: String
  let readerPage: Int
  let readerTotalPages: Int
  let readerFontSize: Double
  let readerRoute: String
  let readerCatalog: [ReaderCatalogBook]
  let readerShelfPage: Int
  let readerShelfPageCount: Int
  let readerDownloaded: Bool
  let hasReaderPageCache: Bool
  let streak: Int
  let checkedInToday: Bool
  let transcript: String
  let todayPagesRead: Int
  let todayChaptersListened: Int
  let todayReadingMinutes: Int
  let todayListeningMinutes: Int
  let goalsAnnualCurrent: Int
  let goalsAnnualTarget: Int
  let goalsWeeklyCurrent: Int
  let goalsWeeklyTarget: Int
  let goalsLabel: String
  let activeDates: Set<String>

  var progress: Double {
    guard duration > 0 else { return 0 }
    return min(1, max(0, Double(position) / Double(duration)))
  }

  static func load(family: WidgetFamily? = nil) -> BooklynnEntry {
    let d = WidgetConfig.defaults
    let hasSignedInFlag = d?.object(forKey: "signed_in") != nil
    let signedIn = hasSignedInFlag ? (d?.bool(forKey: "signed_in") ?? false) : true

    var shelf: [ShelfBook] = []
    if let rawCatalog = d?.string(forKey: "listening_catalog"),
       let data = rawCatalog.data(using: .utf8),
       let items = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
      for (idx, item) in items.enumerated() {
        let title = (item["title"] as? String) ?? ""
        if title.isEmpty { continue }
        let route = (item["route"] as? String) ?? ""
        let id = (item["id"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "shelf_\(idx)_\(route)"
        shelf.append(ShelfBook(
          id: id,
          title: title,
          author: (item["author"] as? String) ?? "",
          cover: (item["cover"] as? String) ?? "",
          route: route
        ))
      }
    }

    if shelf.isEmpty {
      for i in 0..<3 {
        guard let id = d?.string(forKey: "shelf_\(i)_id"), !id.isEmpty else { continue }
        shelf.append(ShelfBook(
          id: id,
          title: d?.string(forKey: "shelf_\(i)_title") ?? "Audiobook",
          author: "",
          cover: d?.string(forKey: "shelf_\(i)_cover") ?? "",
          route: d?.string(forKey: "shelf_\(i)_route") ?? "/audiobooks/\(id)/player"
        ))
      }
    }

    var readerCatalog: [ReaderCatalogBook] = []
    if let rawReaderCatalog = d?.string(forKey: "reader_catalog"),
       let data = rawReaderCatalog.data(using: .utf8),
       let items = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
      // Defensive cap even if an older payload is still in shared defaults.
      for item in items.prefix(24) {
        let fileId = (item["fileId"] as? String) ?? ""
        let title = (item["title"] as? String) ?? ""
        if fileId.isEmpty || title.isEmpty { continue }
        let savedPos = d.flatMap { BooklynnReaderCache.savedWidgetPosition(defaults: $0, fileId: fileId) }
        let catalogUpdatedAt = (item["updatedAtMs"] as? NSNumber)?.int64Value ?? 0
        let savedUpdatedAt = (savedPos?["updatedAtMs"] as? NSNumber)?.int64Value ?? 0
        let itemPage = max(0, (item["page"] as? NSNumber)?.intValue ?? 0)
        let savedPage = max(0, (savedPos?["page"] as? NSNumber)?.intValue ?? 0)
        let effectivePage = (savedPage > 0 && savedUpdatedAt >= catalogUpdatedAt) ? savedPage : itemPage
        let itemTotal = max(0, (item["totalPages"] as? NSNumber)?.intValue ?? 0)
        let savedTotal = max(0, (savedPos?["totalPages"] as? NSNumber)?.intValue ?? 0)
        readerCatalog.append(ReaderCatalogBook(
          bookId: (item["bookId"] as? String) ?? "",
          fileId: fileId,
          title: title,
          format: (item["format"] as? String) ?? "PDF",
          cover: (item["cover"] as? String) ?? "",
          route: (item["route"] as? String) ?? "",
          page: effectivePage,
          totalPages: max(itemTotal, savedTotal),
          downloaded: (item["downloaded"] as? Bool)
            ?? !(((item["localPath"] as? String) ?? "").isEmpty)
        ))
      }
    }

    let shelfPageSize = family == .systemLarge ? 6 : 3
    let shelfPageCount = max(1, (readerCatalog.count + shelfPageSize - 1) / shelfPageSize)
    let storedShelfPage = max(1, d?.integer(forKey: "reader_shelf_page") ?? 1)
    let shelfPage = min(shelfPageCount, storedShelfPage)

    let checkInDates = Set(d?.stringArray(forKey: "reading_check_in_dates") ?? [])
    let frozenDates = Set(d?.stringArray(forKey: "reading_frozen_dates") ?? [])
    let (computedStreak, computedToday) = computeStreak(
      dates: checkInDates,
      frozenDates: frozenDates,
      fallbackStreak: d?.integer(forKey: "reading_streak") ?? 0,
      fallbackToday: d?.bool(forKey: "streak_checked_in_today") ?? false,
      syncedDate: d?.string(forKey: "streak_synced_date") ?? ""
    )

    let readerFileId = d?.string(forKey: "reader_file_id") ?? ""
    var readerPage = max(0, d?.integer(forKey: "reader_page") ?? 0)
    var readerTotalPages = d?.integer(forKey: "reader_total_pages") ?? 0
    let savedFont = d?.double(forKey: "reader_font_size") ?? 0
    let fontSize = savedFont > 0 ? savedFont : 13.5
    var rawReaderText = d?.string(forKey: "reader_text") ?? ""
    var readerPageImage = d?.string(forKey: "reader_page_image") ?? ""
    if !readerFileId.isEmpty {
      if let d,
         let savedPos = BooklynnReaderCache.savedWidgetPosition(defaults: d, fileId: readerFileId),
         let savedPage = (savedPos["page"] as? NSNumber)?.intValue,
         savedPage >= 1 {
        let savedUpdatedAtMs = (savedPos["updatedAtMs"] as? NSNumber)?.int64Value ?? 0
        let localUpdatedAtMs = Int64((d.double(forKey: "reader_updated_at_ms")) )
        // Prefer the newer position (timestamp-based), not the highest page.
        if savedUpdatedAtMs >= localUpdatedAtMs {
          readerPage = savedPage
          if let savedTotal = (savedPos["totalPages"] as? NSNumber)?.intValue, savedTotal > 0 {
            readerTotalPages = savedTotal
          }
          rawReaderText = ""
          readerPageImage = ""
        }
      }
      if readerPage > 0 {
        if rawReaderText.isEmpty,
           let cachedText = BooklynnReaderCache.loadPageText(fileId: readerFileId, page: readerPage) {
          rawReaderText = cachedText
        }
        if readerPageImage.isEmpty,
           let cachedImage = BooklynnReaderCache.loadPageImage(fileId: readerFileId, page: readerPage) {
          readerPageImage = cachedImage
        }
      }
    }
    let readerTitle = d?.string(forKey: "reader_title") ?? ""
    let readerDownloaded = (d?.object(forKey: "reader_downloaded") as? Bool) ?? true
    let hasSelectedBook = !readerFileId.isEmpty || !readerTitle.isEmpty
    let selectedStillActive = readerCatalog.isEmpty ||
      readerCatalog.contains(where: { $0.fileId == readerFileId })
    let readerBrowsing: Bool = {
      if !hasSelectedBook || (!readerFileId.isEmpty && !selectedStillActive) {
        return true
      }
      return (d?.object(forKey: "reader_browsing") as? Bool) ?? false
    }()

    let nowPlayingTitle = d?.string(forKey: "now_playing_title") ?? ""
    let nowPlayingAuthor = d?.string(forKey: "now_playing_author") ?? ""
    let nowPlayingSubtitle = d?.string(forKey: "now_playing_subtitle") ?? ""
    let nowPlayingCover = d?.string(forKey: "now_playing_cover") ?? ""
    let nowPlayingRoute = d?.string(forKey: "now_playing_route") ?? ""

    let fallbackShelf = shelf.first
    let effectiveTitle = !nowPlayingTitle.isEmpty ? nowPlayingTitle : (fallbackShelf?.title ?? "Start an audiobook in Booklynn")
    let effectiveAuthor = !nowPlayingAuthor.isEmpty ? nowPlayingAuthor : (fallbackShelf?.author ?? "")
    let effectiveSubtitle = !nowPlayingSubtitle.isEmpty ? nowPlayingSubtitle : effectiveAuthor
    let effectiveCover = !nowPlayingCover.isEmpty ? nowPlayingCover : (fallbackShelf?.cover ?? "")
    let effectiveRoute = !nowPlayingRoute.isEmpty ? nowPlayingRoute : (fallbackShelf?.route ?? "/audiobooks")

    return BooklynnEntry(
      date: Date(),
      signedIn: signedIn,
      title: effectiveTitle,
      author: effectiveAuthor,
      subtitle: effectiveSubtitle,
      audiobookId: d?.string(forKey: "audiobook_id") ?? "",
      cover: effectiveCover,
      route: effectiveRoute,
      speed: d?.string(forKey: "now_playing_speed") ?? "",
      isPlaying: d?.bool(forKey: "is_playing") ?? false,
      position: d?.integer(forKey: "position_ms") ?? 0,
      duration: d?.integer(forKey: "duration_ms") ?? 0,
      shelf: shelf,
      readerBrowsing: readerBrowsing,
      readerBookId: d?.string(forKey: "reader_book_id") ?? "",
      readerFileId: readerFileId,
      readerTitle: readerTitle.isEmpty ? "Booklynn reader" : readerTitle,
      readerFormat: d?.string(forKey: "reader_format") ?? "PDF",
      readerText: rawReaderText,
      readerPageImage: readerPageImage,
      readerPage: readerPage,
      readerTotalPages: readerTotalPages,
      readerFontSize: fontSize,
      readerRoute: d?.string(forKey: "reader_route") ?? "/library",
      readerCatalog: readerCatalog,
      readerShelfPage: shelfPage,
      readerShelfPageCount: shelfPageCount,
      readerDownloaded: readerDownloaded,
      hasReaderPageCache: readerDownloaded && !readerFileId.isEmpty && BooklynnReaderCache.hasAdjacentPages(fileId: readerFileId, page: max(1, readerPage)),
      streak: computedStreak,
      checkedInToday: computedToday,
      transcript: d?.string(forKey: "latest_transcript") ?? "",
      todayPagesRead: max(0, d?.integer(forKey: "today_pages_read") ?? 0),
      todayChaptersListened: max(0, d?.integer(forKey: "today_chapters_listened") ?? 0),
      todayReadingMinutes: max(0, d?.integer(forKey: "today_reading_minutes") ?? 0),
      todayListeningMinutes: max(0, d?.integer(forKey: "today_listening_minutes") ?? 0),
      goalsAnnualCurrent: max(0, d?.integer(forKey: "goals_annual_current") ?? 0),
      goalsAnnualTarget: max(0, d?.integer(forKey: "goals_annual_target") ?? 0),
      goalsWeeklyCurrent: max(0, d?.integer(forKey: "goals_weekly_current") ?? 0),
      goalsWeeklyTarget: max(0, d?.integer(forKey: "goals_weekly_target") ?? 0),
      goalsLabel: d?.string(forKey: "goals_label") ?? "Reading Goals",
      activeDates: checkInDates
    )
  }

  private static func computeStreak(
    dates: Set<String>,
    frozenDates: Set<String>,
    fallbackStreak: Int,
    fallbackToday: Bool,
    syncedDate: String
  ) -> (Int, Bool) {
    let clampedFallback = max(0, fallbackStreak)
    let formatter = DateFormatter()
    formatter.calendar = Calendar(identifier: .iso8601)
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = TimeZone.current
    formatter.dateFormat = "yyyy-MM-dd"

    let now = Date()
    let todayKey = formatter.string(from: now)
    let yesterdayDate = Calendar.current.date(byAdding: .day, value: -1, to: now) ?? now
    let yesterdayKey = formatter.string(from: yesterdayDate)
    let syncedToday = syncedDate == todayKey
    let syncedFresh = syncedDate.isEmpty || syncedToday || syncedDate == yesterdayKey

    let checkedToday = dates.contains(todayKey) || ((syncedDate.isEmpty || syncedToday) && fallbackToday)

    if dates.isEmpty {
      if syncedFresh {
        return (clampedFallback, checkedToday)
      }
      return (0, false)
    }

    var cursor = now
    if !dates.contains(todayKey) && !frozenDates.contains(todayKey) {
      cursor = yesterdayDate
    }
    var count = 0
    while true {
      let key = formatter.string(from: cursor)
      if dates.contains(key) {
        count += 1
      } else if !frozenDates.contains(key) {
        break
      }
      guard let prev = Calendar.current.date(byAdding: .day, value: -1, to: cursor) else { break }
      cursor = prev
    }

    if count == 0 {
      if syncedFresh && clampedFallback > 0 {
        return (clampedFallback, checkedToday)
      }
      return (0, checkedToday)
    }
    return (syncedFresh ? max(count, clampedFallback) : count, checkedToday)
  }
}

// MARK: - Timeline provider

struct BooklynnProvider: TimelineProvider {
  func placeholder(in context: Context) -> BooklynnEntry {
    BooklynnEntry.load(family: context.family)
  }

  func getSnapshot(in context: Context, completion: @escaping (BooklynnEntry) -> Void) {
    completion(BooklynnEntry.load(family: context.family))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<BooklynnEntry>) -> Void) {
    let entry = BooklynnEntry.load(family: context.family)
    let nextMidnight = Calendar.current.nextDate(
      after: Date(),
      matching: DateComponents(hour: 0, minute: 1),
      matchingPolicy: .nextTime
    ) ?? Date().addingTimeInterval(900)
    let refreshAt = min(Date().addingTimeInterval(900), nextMidnight)
    completion(Timeline(entries: [entry], policy: .after(refreshAt)))
  }
}

// MARK: - Widget variants

enum BooklynnWidgetType: String {
  case nowPlaying = "AudiobookNowPlayingWidget"
  case shelf = "AudiobookShelfWidget"
  case reader = "ReaderWidget"
  case streak = "ReadingStreakWidget"
  case transcript = "TranscriptWidget"
  case todayActivity = "TodayActivityWidget"
  case goals = "ReadingGoalsWidget"
  case calendar = "ReadingCalendarWidget"

  var name: String {
    switch self {
    case .nowPlaying: return "Booklynn Now Playing"
    case .shelf: return "Booklynn Listening Shelf"
    case .reader: return "Booklynn PDF & EPUB Reader"
    case .streak: return "Booklynn Reading Streak"
    case .transcript: return "Booklynn Voice Notes"
    case .todayActivity: return "Booklynn Today's Activity"
    case .goals: return "Booklynn Reading Goals"
    case .calendar: return "Booklynn Reading Calendar"
    }
  }

  var description: String {
    switch self {
    case .nowPlaying: return "Displays your currently playing Booklynn audiobook with controls."
    case .shelf: return "Jump back into your recent audiobooks."
    case .reader: return "Read PDF and EPUB books directly from your Home Screen."
    case .streak: return "Track your daily Booklynn reading streak."
    case .transcript: return "Latest voice note and quick dictation shortcut."
    case .todayActivity: return "Pages read, chapters listened, and reading/listening time today."
    case .goals: return "Track your annual and weekly reading goals."
    case .calendar: return "Monthly active reading calendar and current streak."
    }
  }

  var families: [WidgetFamily] {
    switch self {
    case .nowPlaying:
      return [.systemSmall, .systemMedium]
    case .shelf:
      return [.systemSmall, .systemMedium, .systemLarge]
    case .reader:
      return [.systemMedium, .systemLarge]
    case .streak:
      return [.systemSmall]
    case .transcript:
      return [.systemMedium, .systemLarge]
    case .todayActivity, .goals:
      return [.systemSmall, .systemMedium]
    case .calendar:
      return [.systemSmall, .systemMedium, .systemLarge]
    }
  }
}

// MARK: - Clay UI Helpers

private struct BooklynnCoverView: View {
  let coverPath: String
  let fallbackIcon: String
  let size: CGSize
  let cornerRadius: CGFloat

  var body: some View {
    Group {
      if let url = BooklynnWidgetGroup.coverFileURL(relativePath: coverPath),
         let image = UIImage(contentsOfFile: url.path) {
        Image(uiImage: image)
          .resizable()
          .scaledToFill()
      } else {
        ZStack {
          LinearGradient(
            colors: [WidgetConfig.lavenderTop, WidgetConfig.lavenderMid],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
          )
          Image(systemName: fallbackIcon)
            .font(.system(size: min(size.width, size.height) * 0.42, weight: .semibold))
            .foregroundColor(WidgetConfig.purpleMid)
        }
      }
    }
    .frame(width: size.width, height: size.height)
    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        .stroke(Color.white.opacity(0.9), lineWidth: 1)
    )
    .shadow(color: WidgetConfig.inkPrimary.opacity(0.10), radius: 3, x: 0, y: 2)
  }
}

private struct BooklynnSparklesView: View {
  var body: some View {
    HStack(spacing: 2) {
      Image(systemName: "sparkle")
        .font(.system(size: 13, weight: .bold))
        .foregroundColor(WidgetConfig.peach)
      VStack(spacing: 1) {
        Circle()
          .fill(Color(red: 0.710, green: 0.663, blue: 0.875))
          .frame(width: 4, height: 4)
        Image(systemName: "sparkle")
          .font(.system(size: 8, weight: .bold))
          .foregroundColor(Color(red: 0.969, green: 0.835, blue: 0.404))
      }
    }
  }
}

private struct BooklynnProgressBar: View {
  let value: Double

  var body: some View {
    GeometryReader { geo in
      ZStack(alignment: .leading) {
        Capsule()
          .fill(WidgetConfig.lilacTrack)
        Capsule()
          .fill(WidgetConfig.peach)
          .frame(width: max(0, geo.size.width * CGFloat(min(1, max(0, value)))))
      }
    }
    .frame(height: 5)
  }
}

private struct ClayPurplePillStyle: View {
  let title: String
  var fontSize: CGFloat = 13
  var horizontalPadding: CGFloat = 14
  var height: CGFloat = 34

  var body: some View {
    Text(title)
      .font(.system(size: fontSize, weight: .bold, design: .rounded))
      .foregroundColor(.white)
      .lineLimit(1)
      .padding(.horizontal, horizontalPadding)
      .frame(height: height)
      .background(
        LinearGradient(
          colors: [WidgetConfig.purpleTop, WidgetConfig.purpleMid, WidgetConfig.purpleBottom],
          startPoint: .top,
          endPoint: .bottom
        )
      )
      .clipShape(Capsule())
      .overlay(
        Capsule()
          .stroke(Color(red: 0.675, green: 0.627, blue: 0.969).opacity(0.8), lineWidth: 1)
      )
      .shadow(color: WidgetConfig.purpleBottom.opacity(0.32), radius: 3, x: 0, y: 2)
  }
}

private struct ClayChipPillStyle: View {
  let title: String
  var fontSize: CGFloat = 12
  var height: CGFloat = 34
  var width: CGFloat? = nil
  var completed: Bool = false

  var body: some View {
    Text(title)
      .font(.system(size: fontSize, weight: .bold, design: .rounded))
      .foregroundColor(WidgetConfig.inkPrimary)
      .lineLimit(1)
      .padding(.horizontal, width == nil ? 10 : 0)
      .frame(width: width, height: height)
      .background(
        LinearGradient(
          colors: completed
            ? [Color.white, Color(red: 0.969, green: 0.957, blue: 0.965), Color(red: 0.918, green: 0.894, blue: 0.925)]
            : [WidgetConfig.chipTop, WidgetConfig.chipMid, WidgetConfig.chipBottom],
          startPoint: .top,
          endPoint: .bottom
        )
      )
      .clipShape(Capsule())
      .overlay(
        Capsule()
          .stroke(Color.white, lineWidth: 1)
      )
      .shadow(color: WidgetConfig.inkPrimary.opacity(0.12), radius: 2, x: 0, y: 2)
  }
}

// MARK: - Root widget view

struct BooklynnWidgetView: View {
  @Environment(\.widgetFamily) private var family
  let entry: BooklynnEntry
  let type: BooklynnWidgetType

  var body: some View {
    if #available(iOS 17.0, *) {
      content
        .containerBackground(for: .widget) {
          backgroundGradient
        }
    } else {
      content
        .padding(14)
        .background(backgroundGradient)
    }
  }

  private var backgroundGradient: LinearGradient {
    switch type {
    case .nowPlaying:
      return LinearGradient(
        colors: [WidgetConfig.lavenderTop, WidgetConfig.lavenderMid, WidgetConfig.lavenderBottom],
        startPoint: .top,
        endPoint: .bottom
      )
    case .reader:
      return LinearGradient(
        colors: [WidgetConfig.parchmentTop, WidgetConfig.parchmentMid, WidgetConfig.parchmentBottom],
        startPoint: .top,
        endPoint: .bottom
      )
    default:
      return LinearGradient(
        colors: [WidgetConfig.warmTop, WidgetConfig.warmMid, WidgetConfig.warmBottom],
        startPoint: .top,
        endPoint: .bottom
      )
    }
  }

  private var defaultRoute: String {
    if !entry.signedIn {
      return "/home"
    }
    switch type {
    case .nowPlaying:
      return entry.route.isEmpty ? "/audiobooks" : entry.route
    case .shelf:
      return "/audiobooks"
    case .reader:
      return entry.readerBrowsing ? "/library" : (entry.readerRoute.isEmpty ? "/library" : entry.readerRoute)
    case .streak:
      return "/tracker/reading"
    case .transcript:
      return "/voice-recorder"
    case .todayActivity:
      return "/tracker/reading"
    case .goals:
      return "/tracker/goals"
    case .calendar:
      return "/tracker/calendar"
    }
  }

  @ViewBuilder
  private var content: some View {
    Group {
      switch type {
      case .nowPlaying:
        nowPlayingView
      case .shelf:
        shelfView(wide: family == .systemLarge)
      case .reader:
        readerView
      case .streak:
        streakView
      case .transcript:
        transcriptView
      case .todayActivity:
        todayActivityView
      case .goals:
        readingGoalsView
      case .calendar:
        readingCalendarView
      }
    }
    .foregroundColor(WidgetConfig.inkPrimary)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .widgetURL(WidgetConfig.routeURL(defaultRoute))
  }

  // MARK: - 1. Audiobook Compact

  @ViewBuilder
  private var compactPlayer: some View {
    if !entry.signedIn {
      signedOutView(message: "Sign in to Booklynn to listen.")
    } else if family == .systemSmall {
      VStack(alignment: .leading, spacing: 8) {
        HStack(spacing: 8) {
          BooklynnCoverView(
            coverPath: entry.cover,
            fallbackIcon: "headphones",
            size: CGSize(width: 44, height: 44),
            cornerRadius: 10
          )
          Spacer(minLength: 0)
          BooklynnSparklesView()
        }

        Text(entry.title)
          .font(.system(size: 13.5, weight: .bold, design: .rounded))
          .foregroundColor(WidgetConfig.inkPrimary)
          .lineLimit(2)

        if entry.duration > 0 {
          BooklynnProgressBar(value: entry.progress)
        }

        Spacer(minLength: 0)

        audioActionButton(
          route: entry.route,
          command: "toggle",
          title: entry.isPlaying ? "Pause" : "Play",
          bookTitle: entry.title,
          bookAuthor: entry.subtitle,
          primary: true,
          fullWidth: true
        )
      }
    } else {
      HStack(spacing: 12) {
        BooklynnCoverView(
          coverPath: entry.cover,
          fallbackIcon: "headphones",
          size: CGSize(width: 54, height: 54),
          cornerRadius: 12
        )

        VStack(alignment: .leading, spacing: 3) {
          Text(entry.title)
            .font(.system(size: 14, weight: .bold, design: .rounded))
            .foregroundColor(WidgetConfig.inkPrimary)
            .lineLimit(2)

          if !entry.subtitle.isEmpty {
            Text(entry.subtitle)
              .font(.system(size: 11.5, weight: .medium, design: .rounded))
              .foregroundColor(WidgetConfig.inkSecondary)
              .lineLimit(1)
          }

          if entry.duration > 0 {
            BooklynnProgressBar(value: entry.progress)
              .padding(.top, 2)
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)

        audioActionButton(
          route: entry.route,
          command: "toggle",
          title: entry.isPlaying ? "Pause" : "Play",
          bookTitle: entry.title,
          bookAuthor: entry.subtitle,
          primary: true
        )
      }
      .frame(maxHeight: .infinity)
    }
  }

  // MARK: - 2. Audiobook Expanded

  @ViewBuilder
  private var expandedPlayer: some View {
    if !entry.signedIn {
      signedOutView(message: "Sign in to Booklynn to listen.")
    } else {
      HStack(spacing: 12) {
        BooklynnCoverView(
          coverPath: entry.cover,
          fallbackIcon: "headphones",
          size: CGSize(width: 68, height: 68),
          cornerRadius: 14
        )

        VStack(alignment: .leading, spacing: 4) {
          HStack(alignment: .top, spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
              Text(entry.title)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundColor(WidgetConfig.inkPrimary)
                .lineLimit(1)

              if !entry.subtitle.isEmpty {
                Text(entry.subtitle)
                  .font(.system(size: 11.5, weight: .medium, design: .rounded))
                  .foregroundColor(WidgetConfig.inkSecondary)
                  .lineLimit(1)
              }
            }
            Spacer(minLength: 0)
            HStack(spacing: 4) {
              BooklynnSparklesView()
              if !entry.speed.isEmpty {
                Text(entry.speed)
                  .font(.system(size: 10.5, weight: .bold, design: .rounded))
                  .foregroundColor(WidgetConfig.inkSecondary)
                  .padding(.horizontal, 6)
                  .padding(.vertical, 2)
                  .background(WidgetConfig.peachBadge)
                  .clipShape(Capsule())
              }
            }
          }

          if entry.duration > 0 {
            BooklynnProgressBar(value: entry.progress)
              .padding(.vertical, 2)
          }

          Spacer(minLength: 0)

          HStack(spacing: 8) {
            audioActionButton(
              route: entry.route,
              command: "rewind",
              title: "−15s",
              bookTitle: entry.title,
              bookAuthor: entry.subtitle,
              primary: false
            )
            audioActionButton(
              route: entry.route,
              command: "toggle",
              title: entry.isPlaying ? "Pause" : "Play",
              bookTitle: entry.title,
              bookAuthor: entry.subtitle,
              primary: true
            )
            audioActionButton(
              route: entry.route,
              command: "forward",
              title: "+30s",
              bookTitle: entry.title,
              bookAuthor: entry.subtitle,
              primary: false
            )
          }
        }
      }
      .frame(maxHeight: .infinity)
    }
  }

  // MARK: - 3. Audiobook Now Playing

  @ViewBuilder
  private var nowPlayingView: some View {
    if !entry.signedIn {
      signedOutView(message: "Sign in to Booklynn to listen.")
    } else {
      HStack(spacing: 12) {
        BooklynnCoverView(
          coverPath: entry.cover,
          fallbackIcon: "headphones",
          size: CGSize(width: 74, height: 74),
          cornerRadius: 14
        )

        VStack(alignment: .leading, spacing: 4) {
          HStack {
            Text(entry.isPlaying ? "NOW PLAYING" : "RECENTLY PLAYED")
              .font(.system(size: 10, weight: .bold, design: .rounded))
              .foregroundColor(WidgetConfig.purpleMid)
            Spacer(minLength: 0)
            BooklynnSparklesView()
          }

          Text(entry.title)
            .font(.system(size: 14.5, weight: .bold, design: .rounded))
            .foregroundColor(WidgetConfig.inkHeading)
            .lineLimit(1)

          Text(entry.author.isEmpty ? "Booklynn Audiobook" : entry.author)
            .font(.system(size: 12, weight: .medium, design: .rounded))
            .foregroundColor(WidgetConfig.inkSecondary)
            .lineLimit(1)

          Spacer(minLength: 0)

          BooklynnProgressBar(value: entry.progress)

          HStack(spacing: 6) {
            audioActionButton(
              route: entry.route,
              command: "rewind",
              title: "−15s",
              bookTitle: entry.title,
              bookAuthor: entry.subtitle,
              primary: false
            )
            audioActionButton(
              route: entry.route,
              command: "toggle",
              title: entry.isPlaying ? "Pause" : "Play",
              bookTitle: entry.title,
              bookAuthor: entry.subtitle,
              primary: true,
              fullWidth: true
            )
            audioActionButton(
              route: entry.route,
              command: "forward",
              title: "+30s",
              bookTitle: entry.title,
              bookAuthor: entry.subtitle,
              primary: false
            )
          }

          if entry.duration > 0 {
            HStack {
              Text(entry.isPlaying ? "Playing" : "Paused")
                .foregroundColor(WidgetConfig.inkSecondary)
              Spacer()
              Text("\(formatTime(entry.position)) / \(formatTime(entry.duration))")
                .foregroundColor(WidgetConfig.inkSecondary)
            }
            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
          }
        }
      }
      .frame(maxHeight: .infinity)
    }
  }

  // MARK: - 4 & 5. Audiobook Shelves

  @ViewBuilder
  private func shelfView(wide: Bool) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      if wide {
        HStack {
          Spacer()
          Link(destination: WidgetConfig.routeURL("/audiobooks")) {
            ClayPurplePillStyle(title: "Continue listening", fontSize: 13.5, horizontalPadding: 18, height: 34)
          }
          Spacer()
        }
      } else {
        HStack(spacing: 6) {
          BooklynnSparklesView()
          Text("Listening shelf")
            .font(.system(size: 13.5, weight: .bold, design: .rounded))
            .foregroundColor(WidgetConfig.inkPrimary)
            .lineLimit(1)
          Spacer(minLength: 0)
        }
      }

      ZStack {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
          .fill(
            LinearGradient(
              colors: [WidgetConfig.wellTop, WidgetConfig.wellBottom],
              startPoint: .top,
              endPoint: .bottom
            )
          )
          .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
              .stroke(Color.white.opacity(0.9), lineWidth: 1)
          )

        if !entry.signedIn {
          Text("Sign in to Booklynn to see your audiobooks.")
            .font(.system(size: 12, weight: .medium, design: .rounded))
            .foregroundColor(WidgetConfig.inkMuted)
            .multilineTextAlignment(.center)
            .padding(10)
        } else if entry.shelf.isEmpty {
          Text("Audiobooks you start will appear here.")
            .font(.system(size: 12, weight: .medium, design: .rounded))
            .foregroundColor(WidgetConfig.inkMuted)
            .multilineTextAlignment(.center)
            .padding(10)
        } else {
          let maxCount = wide ? (family == .systemLarge ? 8 : 4) : (family == .systemSmall ? 2 : 4)
          let columnsCount = wide ? 4 : (family == .systemSmall ? 2 : 4)
          let books = Array(entry.shelf.prefix(maxCount))
          let rows = stride(from: 0, to: books.count, by: columnsCount).map {
            Array(books[$0..<min($0 + columnsCount, books.count)])
          }

          VStack(spacing: 6) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
              HStack(spacing: 6) {
                ForEach(row) { book in
                  shelfBookCard(book: book, compact: family == .systemSmall)
                }
                if row.count < columnsCount {
                  ForEach(0..<(columnsCount - row.count), id: \.self) { _ in
                    Spacer().frame(maxWidth: .infinity)
                  }
                }
              }
            }
          }
          .padding(8)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
  }

  @ViewBuilder
  private func shelfBookCard(book: ShelfBook, compact: Bool) -> some View {
    let activeMatch = entry.isPlaying &&
      entry.route.components(separatedBy: "?").first == book.route.components(separatedBy: "?").first &&
      !entry.route.isEmpty
    let displayTitle = activeMatch ? "❚❚ \(book.title)" : book.title
    let card = VStack(spacing: 4) {
      BooklynnCoverView(
        coverPath: book.cover,
        fallbackIcon: "headphones",
        size: CGSize(width: compact ? 42 : 48, height: compact ? 42 : 52),
        cornerRadius: 8
      )
      Text(displayTitle)
        .font(.system(size: 10, weight: .bold, design: .rounded))
        .foregroundColor(WidgetConfig.inkPrimary)
        .lineLimit(1)
        .multilineTextAlignment(.center)
    }
    .padding(5)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(
      RoundedRectangle(cornerRadius: 12, style: .continuous)
        .fill(
          LinearGradient(
            colors: [WidgetConfig.parchmentTop, WidgetConfig.parchmentMid],
            startPoint: .top,
            endPoint: .bottom
          )
        )
    )
    .overlay(
      RoundedRectangle(cornerRadius: 12, style: .continuous)
        .stroke(Color.white, lineWidth: 1)
    )

    if #available(iOS 17.0, *),
       book.route.hasPrefix("/audiobooks/") || book.route.hasPrefix("/listen/") {
      Button(intent: BooklynnAudioControlIntent(
        route: book.route,
        command: "toggle",
        bookTitle: book.title,
        bookAuthor: book.author
      )) {
        card
      }
      .buttonStyle(.plain)
    } else {
      Link(destination: WidgetConfig.routeURL(book.route.isEmpty ? "/audiobooks" : book.route)) {
        card
      }
    }
  }

  // MARK: - 6. PDF / EPUB Reader

  @ViewBuilder
  private var readerView: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 6) {
        BooklynnSparklesView()
        Text("Booklynn reader")
          .font(.system(size: 15, weight: .bold, design: .rounded))
          .foregroundColor(WidgetConfig.inkHeading)
          .lineLimit(1)
        Spacer(minLength: 0)
      }

      if !entry.signedIn {
        readerEmptyWell(text: "Sign in to Booklynn to see your books.")
      } else {
        // Header pill (toggles shelf <-> active book on iOS 17+)
        let pillLabel = entry.readerBrowsing
          ? (entry.readerCatalog.isEmpty ? "Your books" : "Currently reading")
          : "‹  \(entry.readerTitle)"

        if #available(iOS 17.0, *) {
          if !entry.readerCatalog.isEmpty || !entry.readerBrowsing {
            Button(intent: BooklynnReaderBrowseShelfIntent(browse: !entry.readerBrowsing)) {
              ClayPurplePillStyle(title: pillLabel, fontSize: 13.5, horizontalPadding: 14, height: 34)
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)
          } else {
            Link(destination: WidgetConfig.routeURL("/library")) {
              ClayPurplePillStyle(title: pillLabel, fontSize: 13.5, horizontalPadding: 14, height: 34)
                .frame(maxWidth: .infinity)
            }
          }
        } else {
          Link(destination: WidgetConfig.routeURL(entry.readerRoute)) {
            ClayPurplePillStyle(title: pillLabel, fontSize: 13.5, horizontalPadding: 14, height: 34)
              .frame(maxWidth: .infinity)
          }
        }

        if entry.readerBrowsing {
          if entry.readerCatalog.isEmpty {
            readerEmptyWell(text: "Books in Currently Reading will appear here.")
          } else {
            let booksPerPage = family == .systemLarge ? 6 : 3
            let start = min(
              max(0, (entry.readerShelfPage - 1) * booksPerPage),
              max(0, entry.readerCatalog.count - 1)
            )
            let books = Array(
              entry.readerCatalog[start..<min(start + booksPerPage, entry.readerCatalog.count)]
            )
            let columnsCount = family == .systemLarge
              ? (books.count > 4 ? 3 : 2)
              : (books.count >= 3 ? 3 : 2)
            let rows = stride(from: 0, to: books.count, by: columnsCount).map {
              Array(books[$0..<min($0 + columnsCount, books.count)])
            }
            VStack(spacing: 8) {
              ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 8) {
                  ForEach(row) { book in
                    readerBookCard(book, compactGrid: columnsCount == 3)
                  }
                  if row.count < columnsCount {
                    ForEach(0..<(columnsCount - row.count), id: \.self) { _ in
                      Spacer().frame(maxWidth: .infinity)
                    }
                  }
                }
              }
              HStack(spacing: 6) {
                if #available(iOS 17.0, *) {
                  Button(intent: BooklynnReaderShelfPageIntent(step: -1, pageSize: booksPerPage)) {
                    ClayChipPillStyle(title: "‹", fontSize: 16, height: 28, width: 38)
                  }
                  .buttonStyle(.plain)
                  .opacity(entry.readerShelfPage <= 1 ? 0.45 : 1)
                }
                Spacer(minLength: 0)
                Text("\(entry.readerShelfPage) / \(entry.readerShelfPageCount)")
                  .font(.system(size: 11, weight: .bold, design: .rounded))
                  .foregroundColor(WidgetConfig.inkMuted)
                Spacer(minLength: 0)
                if #available(iOS 17.0, *) {
                  Button(intent: BooklynnReaderShelfPageIntent(step: 1, pageSize: booksPerPage)) {
                    ClayChipPillStyle(title: "›", fontSize: 16, height: 28, width: 38)
                  }
                  .buttonStyle(.plain)
                  .opacity(entry.readerShelfPage >= entry.readerShelfPageCount ? 0.45 : 1)
                }
              }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
          }
        } else {
          Link(destination: WidgetConfig.routeURL(entry.readerRoute.isEmpty ? "/library" : entry.readerRoute)) {
            ZStack(alignment: .topLeading) {
              RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(
                  LinearGradient(
                    colors: [WidgetConfig.paperTop, WidgetConfig.paperMid, WidgetConfig.paperBottom],
                    startPoint: .top,
                    endPoint: .bottom
                  )
                )
                .overlay(
                  RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color(red: 0.918, green: 0.890, blue: 0.816), lineWidth: 1)
                )

              if !entry.readerDownloaded {
                Text("Download in Booklynn to read here.")
                  .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                  .foregroundColor(WidgetConfig.inkMuted)
                  .multilineTextAlignment(.center)
                  .padding(14)
                  .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
              } else if !entry.readerPageImage.isEmpty,
                        let imageURL = BooklynnWidgetGroup.coverFileURL(relativePath: entry.readerPageImage),
                        let pageImage = UIImage(contentsOfFile: imageURL.path) {
                VStack(spacing: 4) {
                  Image(uiImage: pageImage)
                    .resizable()
                    .scaledToFit()
                    .padding(8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                  Text("Image page · open in Booklynn for OCR")
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .foregroundColor(WidgetConfig.inkMuted)
                }
              } else {
                Text(entry.readerText.isEmpty ? "Open Booklynn to continue reading \(entry.readerTitle)." : entry.readerText)
                  .font(.system(size: CGFloat(entry.readerFontSize), weight: .regular, design: .serif))
                  .foregroundColor(Color(red: 0.090, green: 0.078, blue: 0.114))
                  .lineSpacing(3.5)
                  .lineLimit(family == .systemLarge ? 12 : 4)
                  .padding(12)
                  .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
              }
            }
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)

          readerNavigationBar
        }
      }
    }
  }

  @ViewBuilder
  private func readerBookCard(_ book: ReaderCatalogBook, compactGrid: Bool = false) -> some View {
    let coverSize = CGSize(
      width: compactGrid ? 42 : 56,
      height: family == .systemLarge ? (compactGrid ? 58 : 72) : (compactGrid ? 42 : 46)
    )
    let subtitle = !book.downloaded
      ? "Download in Booklynn"
      : (book.page > 0
        ? (book.totalPages > 0 ? "\(book.format) · \(book.page)/\(book.totalPages)" : "\(book.format) · p.\(book.page)")
        : book.format)
    let card = VStack(spacing: compactGrid ? 4 : 6) {
      ZStack(alignment: .topTrailing) {
        BooklynnCoverView(
          coverPath: book.cover,
          fallbackIcon: "book.closed.fill",
          size: coverSize,
          cornerRadius: 8
        )
        Text(book.format.uppercased())
          .font(.system(size: 7.5, weight: .heavy, design: .rounded))
          .foregroundColor(.white)
          .padding(.horizontal, 4)
          .padding(.vertical, 2)
          .background(WidgetConfig.purpleMid)
          .clipShape(Capsule())
          .padding(3)
      }
      Text(book.title)
        .font(.system(size: compactGrid ? 10 : 10.5, weight: .bold, design: .rounded))
        .foregroundColor(WidgetConfig.inkPrimary)
        .lineLimit(1)
        .multilineTextAlignment(.center)
      Text(subtitle)
        .font(.system(size: 9, weight: .semibold, design: .rounded))
        .foregroundColor(WidgetConfig.inkMuted)
        .lineLimit(1)
    }
    .padding(compactGrid ? 6 : 8)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(
      RoundedRectangle(cornerRadius: 14, style: .continuous)
        .fill(
          LinearGradient(
            colors: [WidgetConfig.parchmentTop, WidgetConfig.parchmentMid, WidgetConfig.parchmentBottom],
            startPoint: .top,
            endPoint: .bottom
          )
        )
    )
    .overlay(
      RoundedRectangle(cornerRadius: 14, style: .continuous)
        .stroke(Color.white, lineWidth: 1)
    )

    if #available(iOS 17.0, *) {
      Button(intent: BooklynnReaderSelectBookIntent(fileId: book.fileId)) {
        card
      }
      .buttonStyle(.plain)
    } else {
      Link(destination: WidgetConfig.routeURL(book.route.isEmpty ? "/library" : book.route)) {
        card
      }
    }
  }

  @ViewBuilder
  private var readerNavigationBar: some View {
    let isImagePage = !entry.readerPageImage.isEmpty
    let canAdjustFont = entry.readerDownloaded && !isImagePage && !entry.readerText.isEmpty
    let statusText: String = {
      if !entry.readerDownloaded {
        return "Not downloaded"
      }
      if isImagePage && entry.readerTotalPages > 0 && entry.readerPage > 0 {
        return "\(entry.readerPage) / \(entry.readerTotalPages) · Image"
      } else if entry.readerTotalPages > 0 && entry.readerPage > 0 {
        return "\(entry.readerFormat) · \(entry.readerPage) / \(entry.readerTotalPages)"
      } else if entry.readerPage > 0 {
        return "Page \(entry.readerPage)"
      }
      return entry.readerFormat
    }()

    HStack(spacing: 6) {
      if #available(iOS 17.0, *), entry.hasReaderPageCache {
        Button(intent: BooklynnReaderTurnIntent(step: -1)) {
          ClayChipPillStyle(title: "‹", fontSize: 17, height: 32, width: 46)
        }
        .buttonStyle(.plain)
      }

      if #available(iOS 17.0, *), canAdjustFont {
        Button(intent: BooklynnReaderFontIntent(delta: -1)) {
          ClayChipPillStyle(title: "−", fontSize: 14, height: 32, width: 32)
        }
        .buttonStyle(.plain)
      }

      Text(statusText)
        .font(.system(size: 11.5, weight: .bold, design: .rounded))
        .foregroundColor(WidgetConfig.inkMuted)
        .lineLimit(1)
        .frame(maxWidth: .infinity)

      if #available(iOS 17.0, *), canAdjustFont {
        Button(intent: BooklynnReaderFontIntent(delta: 1)) {
          ClayChipPillStyle(title: "+", fontSize: 14, height: 32, width: 32)
        }
        .buttonStyle(.plain)
      }

      if #available(iOS 17.0, *), entry.hasReaderPageCache {
        Button(intent: BooklynnReaderTurnIntent(step: 1)) {
          ClayChipPillStyle(title: "›", fontSize: 17, height: 32, width: 46)
        }
        .buttonStyle(.plain)
      }
    }
  }

  private func readerEmptyWell(text: String) -> some View {
    ZStack {
      RoundedRectangle(cornerRadius: 16, style: .continuous)
        .fill(
          LinearGradient(
            colors: [WidgetConfig.paperTop, WidgetConfig.paperMid, WidgetConfig.paperBottom],
            startPoint: .top,
            endPoint: .bottom
          )
        )
        .overlay(
          RoundedRectangle(cornerRadius: 16, style: .continuous)
            .stroke(Color(red: 0.918, green: 0.890, blue: 0.816), lineWidth: 1)
        )
      Text(text)
        .font(.system(size: 12.5, weight: .medium, design: .rounded))
        .foregroundColor(WidgetConfig.inkMuted)
        .multilineTextAlignment(.center)
        .padding(14)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  // MARK: - 7. Reading Streak

  private var streakView: some View {
    VStack(spacing: 6) {
      HStack(spacing: 5) {
        Image(systemName: "star.fill")
          .font(.system(size: 15, weight: .bold))
          .foregroundColor(Color(red: 1.0, green: 0.820, blue: 0.400))
          .shadow(color: Color(red: 0.871, green: 0.651, blue: 0.322), radius: 0, x: 0, y: 1.5)
        Text("Reading streak")
          .font(.system(size: 12.5, weight: .bold, design: .rounded))
          .foregroundColor(WidgetConfig.inkPrimary)
          .lineLimit(1)
      }

      Spacer(minLength: 0)

      let displayStreak = entry.signedIn ? entry.streak : 0
      Text("\(displayStreak) \(displayStreak == 1 ? "day" : "days")")
        .font(.system(size: 26, weight: .bold, design: .rounded))
        .foregroundColor(Color(red: 0.173, green: 0.137, blue: 0.294))
        .lineLimit(1)
        .minimumScaleFactor(0.7)

      Spacer(minLength: 0)

      let chipText: String = {
        if !entry.signedIn {
          return "Sign in to Booklynn"
        }
        return entry.checkedInToday ? "Today’s visit counted" : "Open Booklynn to count today"
      }()

      ClayChipPillStyle(
        title: chipText,
        fontSize: 10.5,
        height: 32,
        completed: entry.signedIn && entry.checkedInToday
      )
      .frame(maxWidth: .infinity)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  // MARK: - 8. Transcript / Voice Notes

  @ViewBuilder
  private var transcriptView: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 6) {
        BooklynnSparklesView()
        Text("Voice notes")
          .font(.system(size: 14, weight: .bold, design: .rounded))
          .foregroundColor(WidgetConfig.inkPrimary)
        Spacer(minLength: 0)
      }

      Link(destination: WidgetConfig.routeURL(entry.signedIn ? "/voice-recorder?dictate=1" : "/voice-recorder")) {
        ClayPurplePillStyle(
          title: entry.signedIn ? "Start dictation" : "Sign in to dictate",
          fontSize: 13.5,
          horizontalPadding: 14,
          height: 36
        )
        .frame(maxWidth: .infinity)
      }

      ZStack(alignment: .topLeading) {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
          .fill(
            LinearGradient(
              colors: [WidgetConfig.wellTop, WidgetConfig.wellBottom],
              startPoint: .top,
              endPoint: .bottom
            )
          )
          .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
              .stroke(Color.white.opacity(0.9), lineWidth: 1)
          )

        let bodyText: String = {
          if !entry.signedIn {
            return "Sign in to Booklynn to dictate."
          }
          return entry.transcript.isEmpty ? "Tap Start dictation to record a voice note." : entry.transcript
        }()

      Text(bodyText)
          .font(.system(size: 12.5, weight: .regular, design: .rounded))
          .foregroundColor(WidgetConfig.inkPrimary)
          .lineSpacing(2.5)
          .lineLimit(family == .systemLarge ? 11 : 4)
          .padding(12)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
  }

  // MARK: - 6. Today's Activity

  @ViewBuilder
  private var todayActivityView: some View {
    if !entry.signedIn {
      signedOutView(message: "Sign in to view today's activity.")
    } else {
      VStack(alignment: .leading, spacing: 8) {
        HStack(spacing: 6) {
          BooklynnSparklesView()
          Text("Today's activity")
            .font(.system(size: 13.5, weight: .bold, design: .rounded))
            .foregroundColor(WidgetConfig.inkPrimary)
            .lineLimit(1)
          Spacer(minLength: 0)
        }

        if family == .systemSmall {
          VStack(alignment: .leading, spacing: 6) {
            metricRow(label: "Pages read", value: "\(entry.todayPagesRead)")
            metricRow(label: "Chapters", value: "\(entry.todayChaptersListened)")
            metricRow(label: "Reading", value: "\(entry.todayReadingMinutes)m")
            metricRow(label: "Listening", value: "\(entry.todayListeningMinutes)m")
          }
        } else {
          HStack(spacing: 8) {
            statTile(label: "Pages", value: "\(entry.todayPagesRead)")
            statTile(label: "Chapters", value: "\(entry.todayChaptersListened)")
            statTile(label: "Read", value: "\(entry.todayReadingMinutes)m")
            statTile(label: "Listen", value: "\(entry.todayListeningMinutes)m")
          }
        }
        Spacer(minLength: 0)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
  }

  // MARK: - 7. Reading Goals

  @ViewBuilder
  private var readingGoalsView: some View {
    if !entry.signedIn {
      signedOutView(message: "Sign in to track your goals.")
    } else {
      let annualTarget = max(1, entry.goalsAnnualTarget)
      let weeklyTarget = max(1, entry.goalsWeeklyTarget)
      let annualProgress = entry.goalsAnnualTarget > 0 ? min(1.0, Double(entry.goalsAnnualCurrent) / Double(annualTarget)) : 0.0
      let weeklyProgress = entry.goalsWeeklyTarget > 0 ? min(1.0, Double(entry.goalsWeeklyCurrent) / Double(weeklyTarget)) : 0.0
      VStack(alignment: .leading, spacing: 8) {
        HStack(spacing: 6) {
          BooklynnSparklesView()
          Text(entry.goalsLabel)
            .font(.system(size: 13.5, weight: .bold, design: .rounded))
            .foregroundColor(WidgetConfig.inkPrimary)
            .lineLimit(1)
          Spacer(minLength: 0)
        }

        VStack(alignment: .leading, spacing: 4) {
          HStack {
            Text("Annual books")
              .font(.system(size: 11, weight: .semibold, design: .rounded))
              .foregroundColor(WidgetConfig.inkSecondary)
            Spacer()
            Text(entry.goalsAnnualTarget > 0 ? "\(entry.goalsAnnualCurrent) / \(entry.goalsAnnualTarget)" : "Not set")
              .font(.system(size: 11, weight: .bold, design: .rounded))
              .foregroundColor(WidgetConfig.inkPrimary)
          }
          BooklynnProgressBar(value: annualProgress)
        }

        VStack(alignment: .leading, spacing: 4) {
          HStack {
            Text("Weekly goal")
              .font(.system(size: 11, weight: .semibold, design: .rounded))
              .foregroundColor(WidgetConfig.inkSecondary)
            Spacer()
            Text(entry.goalsWeeklyTarget > 0 ? "\(entry.goalsWeeklyCurrent) / \(entry.goalsWeeklyTarget)" : "Not set")
              .font(.system(size: 11, weight: .bold, design: .rounded))
              .foregroundColor(WidgetConfig.inkPrimary)
          }
          BooklynnProgressBar(value: weeklyProgress)
        }

        Spacer(minLength: 0)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
  }

  // MARK: - 8. Reading Calendar

  @ViewBuilder
  private var readingCalendarView: some View {
    if !entry.signedIn {
      signedOutView(message: "Sign in to view your calendar.")
    } else {
      let cal = Calendar.current
      let now = Date()
      let monthTitle: String = {
        let f = DateFormatter()
        f.dateFormat = "MMMM"
        return f.string(from: now)
      }()
      let keyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .iso8601)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
      }()
      let dayCount = family == .systemLarge ? 28 : 7
      let recentDays = (0..<dayCount).compactMap { offset -> (Date, String, Bool)? in
        guard let d = cal.date(byAdding: .day, value: -(dayCount - 1 - offset), to: now) else { return nil }
        let key = keyFormatter.string(from: d)
        return (d, key, entry.activeDates.contains(key))
      }

      VStack(alignment: .leading, spacing: 8) {
        HStack {
          BooklynnSparklesView()
          Text(monthTitle)
            .font(.system(size: 13.5, weight: .bold, design: .rounded))
            .foregroundColor(WidgetConfig.inkPrimary)
          Spacer(minLength: 0)
          Text("\(entry.streak)d streak")
            .font(.system(size: 11, weight: .bold, design: .rounded))
            .foregroundColor(WidgetConfig.purpleMid)
        }

        if family == .systemLarge {
          LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 7), spacing: 5) {
            ForEach(recentDays, id: \.1) { item in
              ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                  .fill(item.2 ? WidgetConfig.purpleMid : WidgetConfig.lilacTrack.opacity(0.6))
                Text("\(cal.component(.day, from: item.0))")
                  .font(.system(size: 10.5, weight: .bold, design: .rounded))
                  .foregroundColor(item.2 ? .white : WidgetConfig.inkSecondary)
              }
              .frame(height: 26)
            }
          }
        } else {
          HStack(spacing: 4) {
            ForEach(recentDays, id: \.1) { item in
              VStack(spacing: 3) {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                  .fill(item.2 ? WidgetConfig.purpleMid : WidgetConfig.lilacTrack.opacity(0.65))
                  .frame(height: 22)
                  .overlay(
                    Text("\(cal.component(.day, from: item.0))")
                      .font(.system(size: 9.5, weight: .bold, design: .rounded))
                      .foregroundColor(item.2 ? .white : WidgetConfig.inkSecondary)
                  )
              }
              .frame(maxWidth: .infinity)
            }
          }
        }

        Spacer(minLength: 0)
        ClayChipPillStyle(
          title: entry.checkedInToday ? "Active today" : "Open calendar",
          fontSize: 10.5,
          height: 28,
          completed: entry.checkedInToday
        )
        .frame(maxWidth: .infinity)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
  }

  private func metricRow(label: String, value: String) -> some View {
    HStack {
      Text(label)
        .font(.system(size: 11, weight: .medium, design: .rounded))
        .foregroundColor(WidgetConfig.inkSecondary)
      Spacer()
      Text(value)
        .font(.system(size: 12, weight: .bold, design: .rounded))
        .foregroundColor(WidgetConfig.inkPrimary)
    }
  }

  private func statTile(label: String, value: String) -> some View {
    VStack(spacing: 4) {
      Text(value)
        .font(.system(size: 16, weight: .bold, design: .rounded))
        .foregroundColor(WidgetConfig.inkPrimary)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
      Text(label)
        .font(.system(size: 10, weight: .semibold, design: .rounded))
        .foregroundColor(WidgetConfig.inkSecondary)
        .lineLimit(1)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .padding(8)
    .background(
      RoundedRectangle(cornerRadius: 12, style: .continuous)
        .fill(Color.white.opacity(0.75))
    )
  }

  // MARK: - Shared Helpers

  @ViewBuilder
  private func audioActionButton(
    route: String,
    command: String,
    title: String,
    bookTitle: String,
    bookAuthor: String,
    primary: Bool,
    fullWidth: Bool = false
  ) -> some View {
    let pill = Group {
      if primary {
        ClayPurplePillStyle(title: title, fontSize: 13, horizontalPadding: 14, height: 34)
      } else {
        ClayChipPillStyle(title: title, fontSize: 12, height: 34, width: 52)
      }
    }
    .frame(maxWidth: fullWidth ? .infinity : nil)

    if #available(iOS 17.0, *),
       route.hasPrefix("/audiobooks/") || route.hasPrefix("/listen/") {
      Button(intent: BooklynnAudioControlIntent(
        route: route,
        command: command,
        bookTitle: bookTitle,
        bookAuthor: bookAuthor
      )) {
        pill
      }
      .buttonStyle(.plain)
    } else {
      Link(destination: WidgetConfig.routeURL(route.isEmpty ? "/audiobooks" : route)) {
        pill
      }
    }
  }

  private func signedOutView(message: String) -> some View {
    VStack(spacing: 8) {
      HStack(spacing: 5) {
        BooklynnSparklesView()
        Text("Booklynn")
          .font(.system(size: 13.5, weight: .bold, design: .rounded))
          .foregroundColor(WidgetConfig.inkPrimary)
      }
      Text(message)
        .font(.system(size: 12.5, weight: .medium, design: .rounded))
        .foregroundColor(WidgetConfig.inkMuted)
        .multilineTextAlignment(.center)
      ClayPurplePillStyle(title: "Sign in", fontSize: 12.5, horizontalPadding: 16, height: 30)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  private func formatTime(_ milliseconds: Int) -> String {
    let seconds = max(0, milliseconds / 1000)
    let hours = seconds / 3600
    let mins = (seconds % 3600) / 60
    let secs = seconds % 60
    if hours > 0 {
      return String(format: "%d:%02d:%02d", hours, mins, secs)
    }
    return String(format: "%02d:%02d", mins, secs)
  }
}

// MARK: - Widget registration

private func makeBooklynnWidgetConfiguration(type: BooklynnWidgetType) -> some WidgetConfiguration {
  StaticConfiguration(
    kind: type.rawValue,
    provider: BooklynnProvider()
  ) { entry in
    BooklynnWidgetView(entry: entry, type: type)
  }
  .configurationDisplayName(type.name)
  .description(type.description)
  .supportedFamilies(type.families)
}

struct AudiobookNowPlayingWidget: Widget {
  var body: some WidgetConfiguration { makeBooklynnWidgetConfiguration(type: .nowPlaying) }
}

struct AudiobookShelfWidget: Widget {
  var body: some WidgetConfiguration { makeBooklynnWidgetConfiguration(type: .shelf) }
}

struct ReaderWidget: Widget {
  var body: some WidgetConfiguration { makeBooklynnWidgetConfiguration(type: .reader) }
}

struct ReadingStreakWidget: Widget {
  var body: some WidgetConfiguration { makeBooklynnWidgetConfiguration(type: .streak) }
}

struct TranscriptWidget: Widget {
  var body: some WidgetConfiguration { makeBooklynnWidgetConfiguration(type: .transcript) }
}

struct TodayActivityWidget: Widget {
  var body: some WidgetConfiguration { makeBooklynnWidgetConfiguration(type: .todayActivity) }
}

struct ReadingGoalsWidget: Widget {
  var body: some WidgetConfiguration { makeBooklynnWidgetConfiguration(type: .goals) }
}

struct ReadingCalendarWidget: Widget {
  var body: some WidgetConfiguration { makeBooklynnWidgetConfiguration(type: .calendar) }
}

// MARK: - All eight widgets

@main
struct BooklynnWidgetsBundle: WidgetBundle {
  var body: some Widget {
    AudiobookNowPlayingWidget()
    AudiobookShelfWidget()
    ReaderWidget()
    ReadingStreakWidget()
    TranscriptWidget()
    TodayActivityWidget()
    ReadingGoalsWidget()
    ReadingCalendarWidget()
  }
}

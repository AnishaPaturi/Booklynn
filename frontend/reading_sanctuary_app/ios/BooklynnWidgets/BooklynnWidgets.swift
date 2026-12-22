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

  static let inkPrimary = Color(red: 56.0/255, green: 43.0/255, blue: 37.0/255)
  static let inkHeading = Color(red: 56.0/255, green: 43.0/255, blue: 37.0/255)
  static let inkSecondary = Color(red: 139.0/255, green: 96.0/255, blue: 70.0/255)
  static let inkMuted = Color(red: 0.278, green: 0.243, blue: 0.369)
  static let inkLight = Color(red: 0.965, green: 0.957, blue: 0.996)

  static let peach = Color(red: 197.0/255, green: 143.0/255, blue: 124.0/255)
  static let gold = Color(red: 0.949, green: 0.780, blue: 0.369)
  static let lilacTrack = Color(red: 168.0/255, green: 181.0/255, blue: 162.0/255)
  static let purpleTop = Color(red: 0.545, green: 0.475, blue: 0.957)
  static let purpleMid = Color(red: 0.424, green: 0.361, blue: 0.906)
  static let purpleBottom = Color(red: 0.286, green: 0.216, blue: 0.647)
  static let lavenderTop = Color(red: 1.0, green: 0.976, blue: 0.992)
  static let lavenderMid = Color(red: 0.933, green: 0.886, blue: 0.980)
  static let lavenderBottom = Color(red: 0.835, green: 0.784, blue: 0.961)
  static let warmTop = Color(red: 250.0/255, green: 246.0/255, blue: 239.0/255)
  static let warmMid = Color(red: 237.0/255, green: 224.0/255, blue: 208.0/255)
  static let warmBottom = Color(red: 212.0/255, green: 184.0/255, blue: 150.0/255)
  static let parchmentTop = Color(red: 1.0, green: 0.992, blue: 0.976)
  static let parchmentMid = Color(red: 0.980, green: 0.957, blue: 0.894)
  static let parchmentBottom = Color(red: 0.945, green: 0.906, blue: 0.816)
  static let paperTop = Color(red: 0.929, green: 0.902, blue: 0.831)
  static let paperMid = Color(red: 0.976, green: 0.957, blue: 0.898)
  static let paperBottom = Color(red: 1.0, green: 0.984, blue: 0.937)
  static let wellTop = Color(red: 0.922, green: 0.898, blue: 0.878)
  static let wellBottom = Color(red: 0.976, green: 0.965, blue: 0.949)
  static let darkTop = Color(red: 0.137, green: 0.110, blue: 0.235)
  static let darkMid = Color(red: 0.180, green: 0.149, blue: 0.298)
  static let darkBottom = Color(red: 0.114, green: 0.090, blue: 0.200)
  static let chipTop = Color.white
  static let chipMid = Color(red: 0.961, green: 0.941, blue: 0.980)
  static let chipBottom = Color(red: 0.894, green: 0.859, blue: 0.941)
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

  static func background(_ type: BooklynnWidgetType, dark: Bool) -> LinearGradient {
    if dark {
      return LinearGradient(
        colors: [darkTop, darkMid, darkBottom],
        startPoint: .top,
        endPoint: .bottom
      )
    }
    switch type {
    case .nowPlaying:
      return LinearGradient(
        colors: [lavenderTop, lavenderMid, lavenderBottom],
        startPoint: .top,
        endPoint: .bottom
      )
    case .reader:
      return LinearGradient(
        colors: [parchmentTop, parchmentMid, parchmentBottom],
        startPoint: .top,
        endPoint: .bottom
      )
    default:
      return LinearGradient(
        colors: [warmTop, warmMid, warmBottom],
        startPoint: .top,
        endPoint: .bottom
      )
    }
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

struct TodayWeekPoint: Identifiable {
  var id: String { date }
  let date: String
  let readingMinutes: Int
  let listeningMinutes: Int
  let pagesRead: Int
}

struct TodayData {
  let date: String
  let pagesRead: Int
  let chaptersRead: Int
  let chaptersListened: Int
  let readingMinutes: Int
  let listeningMinutes: Int
  let totalActiveMinutes: Int
  let booksCompleted: Int
  let booksAccessed: [String]
  let goalLabel: String
  let goalCurrent: Int
  let goalTarget: Int
  let goalPercent: Int
  let goalRemaining: Int
  let hasGoal: Bool
  let goalComplete: Bool
  let week: [TodayWeekPoint]
  let previousAvailable: Bool
  let previousPages: Int
  let previousReadingMinutes: Int
  let previousListeningMinutes: Int
  let availability: String

  static func load(defaults d: UserDefaults?, ignoreSnapshot: Bool = false) -> TodayData {
    if !ignoreSnapshot, let data = BooklynnWidgetGroup.snapshotPayload(kind: "today", defaults: d) {
      let formatter = DateFormatter()
      formatter.locale = Locale(identifier: "en_US_POSIX")
      formatter.calendar = Calendar(identifier: .gregorian)
      formatter.dateFormat = "yyyy-MM-dd"
      if let date = data["date"] as? String, !date.isEmpty, date != formatter.string(from: Date()) {
        return load(defaults: nil, ignoreSnapshot: true)
      }
      let weekItems = (data["week"] as? [[String: Any]] ?? []).map { item in
        TodayWeekPoint(
          date: (item["date"] as? String) ?? "",
          readingMinutes: (item["readingMinutes"] as? NSNumber)?.intValue ?? 0,
          listeningMinutes: (item["listeningMinutes"] as? NSNumber)?.intValue ?? 0,
          pagesRead: (item["pagesRead"] as? NSNumber)?.intValue ?? 0
        )
      }
      let previous = data["previousDay"] as? [String: Any] ?? [:]
      return TodayData(
        date: (data["date"] as? String) ?? "",
        pagesRead: (data["pagesRead"] as? NSNumber)?.intValue ?? 0,
        chaptersRead: (data["chaptersRead"] as? NSNumber)?.intValue ?? 0,
        chaptersListened: (data["chaptersListened"] as? NSNumber)?.intValue ?? 0,
        readingMinutes: (data["readingMinutes"] as? NSNumber)?.intValue ?? 0,
        listeningMinutes: (data["listeningMinutes"] as? NSNumber)?.intValue ?? 0,
        totalActiveMinutes: (data["totalActiveMinutes"] as? NSNumber)?.intValue ?? 0,
        booksCompleted: (data["booksCompleted"] as? NSNumber)?.intValue ?? 0,
        booksAccessed: (data["booksAccessed"] as? [String]) ?? [],
        goalLabel: (data["goalLabel"] as? String) ?? "Daily reading",
        goalCurrent: (data["goalCurrent"] as? NSNumber)?.intValue ?? 0,
        goalTarget: (data["goalTarget"] as? NSNumber)?.intValue ?? 0,
        goalPercent: (data["goalPercent"] as? NSNumber)?.intValue ?? 0,
        goalRemaining: (data["goalRemaining"] as? NSNumber)?.intValue ?? 0,
        hasGoal: (data["hasGoal"] as? Bool) ?? false,
        goalComplete: (data["goalComplete"] as? Bool) ?? false,
        week: weekItems,
        previousAvailable: (previous["available"] as? Bool) ?? false,
        previousPages: (previous["pagesRead"] as? NSNumber)?.intValue ?? 0,
        previousReadingMinutes: (previous["readingMinutes"] as? NSNumber)?.intValue ?? 0,
        previousListeningMinutes: (previous["listeningMinutes"] as? NSNumber)?.intValue ?? 0,
        availability: (data["availability"] as? String) ?? "ok"
      )
    }
    let legacyPages = max(0, d?.integer(forKey: "today_pages_read") ?? 0)
    let legacyChapters = max(0, d?.integer(forKey: "today_chapters_listened") ?? 0)
    let legacyReading = max(0, d?.integer(forKey: "today_reading_minutes") ?? 0)
    let legacyListening = max(0, d?.integer(forKey: "today_listening_minutes") ?? 0)
    return TodayData(
      date: "",
      pagesRead: legacyPages,
      chaptersRead: 0,
      chaptersListened: legacyChapters,
      readingMinutes: legacyReading,
      listeningMinutes: legacyListening,
      totalActiveMinutes: legacyReading + legacyListening,
      booksCompleted: 0,
      booksAccessed: [],
      goalLabel: "Daily reading",
      goalCurrent: legacyReading + legacyListening,
      goalTarget: 0,
      goalPercent: 0,
      goalRemaining: 0,
      hasGoal: false,
      goalComplete: false,
      week: [],
      previousAvailable: false,
      previousPages: 0,
      previousReadingMinutes: 0,
      previousListeningMinutes: 0,
      availability: d?.object(forKey: "today_pages_read") != nil ? "ok" : "unavailable"
    )
  }
}

struct StreakWeekDay: Identifiable {
  var id: String { date }
  let date: String
  let active: Bool
  let today: Bool
}

struct StreakData {
  let current: Int
  let longest: Int
  let todayQualified: Bool
  let lastActiveDate: String
  let totalActiveDays: Int
  let week: [StreakWeekDay]
  let monthActiveDates: Set<String>
  let availability: String

  static func load(defaults d: UserDefaults?) -> StreakData {
    if let data = BooklynnWidgetGroup.snapshotPayload(kind: "streak", defaults: d) {
      let weekItems = (data["week"] as? [[String: Any]] ?? []).map { item in
        StreakWeekDay(
          date: (item["date"] as? String) ?? "",
          active: (item["active"] as? Bool) ?? false,
          today: (item["today"] as? Bool) ?? false
        )
      }
      return StreakData(
        current: (data["current"] as? NSNumber)?.intValue ?? 0,
        longest: (data["longest"] as? NSNumber)?.intValue ?? 0,
        todayQualified: (data["todayQualified"] as? Bool) ?? false,
        lastActiveDate: (data["lastActiveDate"] as? String) ?? "",
        totalActiveDays: (data["totalActiveDays"] as? NSNumber)?.intValue ?? 0,
        week: weekItems,
        monthActiveDates: Set((data["monthActiveDates"] as? [String]) ?? []),
        availability: (data["availability"] as? String) ?? "ok"
      )
    }
    // Legacy fallback from flat keys only; no independent streak rules.
    let current = max(0, d?.integer(forKey: "reading_streak") ?? 0)
    let longest = max(current, d?.integer(forKey: "reading_longest_streak") ?? 0)
    let todayQualified = d?.bool(forKey: "streak_checked_in_today") ?? false
    let activeDates = Set(d?.stringArray(forKey: "reading_check_in_dates") ?? [])
    let formatter = DateFormatter()
    formatter.calendar = Calendar(identifier: .iso8601)
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = TimeZone.current
    formatter.dateFormat = "yyyy-MM-dd"
    let now = Date()
    let week = (0..<7).compactMap { offset -> StreakWeekDay? in
      guard let day = Calendar.current.date(byAdding: .day, value: -(6 - offset), to: now) else { return nil }
      let key = formatter.string(from: day)
      return StreakWeekDay(date: key, active: activeDates.contains(key) || (offset == 6 && todayQualified), today: offset == 6)
    }
    return StreakData(
      current: current,
      longest: longest,
      todayQualified: todayQualified,
      lastActiveDate: d?.string(forKey: "streak_last_active_date") ?? "",
      totalActiveDays: d?.integer(forKey: "streak_total_active_days") ?? activeDates.count,
      week: week,
      monthActiveDates: activeDates,
      availability: current > 0 || !activeDates.isEmpty ? "ok" : "unavailable"
    )
  }
}

struct GoalItem: Identifiable {
  let id: String
  let label: String
  let unit: String
  let period: String
  let current: Int
  let target: Int
  let percent: Int
  let remaining: Int
  let completed: Bool
  let expired: Bool
  let daysRemaining: Int
}

struct GoalsData {
  let label: String
  let goals: [GoalItem]
  let needsGoal: Bool

  static func load(defaults d: UserDefaults?) -> GoalsData {
    if let data = BooklynnWidgetGroup.snapshotPayload(kind: "goals", defaults: d) {
      let rawGoals = (data["activeGoals"] as? [[String: Any]]) ?? (data["goals"] as? [[String: Any]]) ?? []
      let items = rawGoals.map { item in
        GoalItem(
          id: (item["id"] as? String) ?? "",
          label: (item["label"] as? String) ?? "Goal",
          unit: (item["unit"] as? String) ?? "",
          period: (item["period"] as? String) ?? "",
          current: (item["current"] as? NSNumber)?.intValue ?? 0,
          target: (item["target"] as? NSNumber)?.intValue ?? 0,
          percent: (item["percent"] as? NSNumber)?.intValue ?? 0,
          remaining: (item["remaining"] as? NSNumber)?.intValue ?? 0,
          completed: (item["completed"] as? Bool) ?? false,
          expired: (item["expired"] as? Bool) ?? false,
          daysRemaining: (item["daysRemaining"] as? NSNumber)?.intValue ?? 0
        )
      }
      return GoalsData(
        label: (data["label"] as? String) ?? "Reading Goals",
        goals: items,
        needsGoal: (data["needsGoal"] as? Bool) ?? items.isEmpty
      )
    }
    let annualCur = max(0, d?.integer(forKey: "goals_annual_current") ?? 0)
    let annualTarget = max(0, d?.integer(forKey: "goals_annual_target") ?? 0)
    let weeklyCur = max(0, d?.integer(forKey: "goals_weekly_current") ?? 0)
    let weeklyTarget = max(0, d?.integer(forKey: "goals_weekly_target") ?? 0)
    var items: [GoalItem] = []
    if annualTarget > 0 {
      let pct = min(100, annualCur * 100 / max(1, annualTarget))
      items.append(GoalItem(id: "annual", label: "Annual books", unit: "books", period: "YEARLY", current: annualCur, target: annualTarget, percent: pct, remaining: max(0, annualTarget - annualCur), completed: annualCur >= annualTarget, expired: false, daysRemaining: 0))
    }
    if weeklyTarget > 0 {
      let pct = min(100, weeklyCur * 100 / max(1, weeklyTarget))
      items.append(GoalItem(id: "weekly", label: "Weekly goal", unit: "books", period: "MONTHLY", current: weeklyCur, target: weeklyTarget, percent: pct, remaining: max(0, weeklyTarget - weeklyCur), completed: weeklyCur >= weeklyTarget, expired: false, daysRemaining: 0))
    }
    return GoalsData(
      label: d?.string(forKey: "goals_label") ?? "Reading Goals",
      goals: items,
      needsGoal: items.isEmpty
    )
  }
}

struct CalendarDayInfo {
  let reading: Bool
  let listening: Bool
  let bookCompleted: Bool
  let pagesRead: Int
  let readingMinutes: Int
  let listeningMinutes: Int
  let chaptersListened: Int
  let booksCompleted: Int

  var active: Bool { reading || listening }
  var state: String {
    if reading && listening { return "both" }
    if reading { return "reading" }
    if listening { return "listening" }
    return "none"
  }
}

struct CalendarData {
  let history: [String: CalendarDayInfo]
  let activeDates: Set<String>

  static func load(defaults d: UserDefaults?) -> CalendarData {
    if let data = BooklynnWidgetGroup.snapshotPayload(kind: "calendar", defaults: d) {
      var history: [String: CalendarDayInfo] = [:]
      for item in (data["history"] as? [[String: Any]]) ?? [] {
        let date = (item["date"] as? String) ?? ""
        if date.isEmpty { continue }
        history[date] = CalendarDayInfo(
          reading: (item["reading"] as? Bool) ?? false,
          listening: (item["listening"] as? Bool) ?? false,
          bookCompleted: (item["bookCompleted"] as? Bool) ?? false,
          pagesRead: (item["pagesRead"] as? NSNumber)?.intValue ?? 0,
          readingMinutes: (item["readingMinutes"] as? NSNumber)?.intValue ?? 0,
          listeningMinutes: (item["listeningMinutes"] as? NSNumber)?.intValue ?? 0,
          chaptersListened: (item["chaptersListened"] as? NSNumber)?.intValue ?? 0,
          booksCompleted: (item["booksCompleted"] as? NSNumber)?.intValue ?? 0
        )
      }
      let days = data["days"] as? [String: [String: Any]] ?? [:]
      for (date, item) in days where history[date] == nil {
        history[date] = CalendarDayInfo(
          reading: (item["reading"] as? Bool) ?? false,
          listening: (item["listening"] as? Bool) ?? false,
          bookCompleted: (item["bookCompleted"] as? Bool) ?? false,
          pagesRead: (item["pagesRead"] as? NSNumber)?.intValue ?? 0,
          readingMinutes: (item["readingMinutes"] as? NSNumber)?.intValue ?? 0,
          listeningMinutes: (item["listeningMinutes"] as? NSNumber)?.intValue ?? 0,
          chaptersListened: (item["chaptersListened"] as? NSNumber)?.intValue ?? 0,
          booksCompleted: (item["booksCompleted"] as? NSNumber)?.intValue ?? 0
        )
      }
      return CalendarData(history: history, activeDates: Set(history.filter { $0.value.active }.keys))
    }
    let dates = Set(d?.stringArray(forKey: "reading_check_in_dates") ?? [])
    var history: [String: CalendarDayInfo] = [:]
    for date in dates {
      history[date] = CalendarDayInfo(reading: true, listening: false, bookCompleted: false, pagesRead: 0, readingMinutes: 0, listeningMinutes: 0, chaptersListened: 0, booksCompleted: 0)
    }
    return CalendarData(history: history, activeDates: dates)
  }
}

struct VoiceRecording: Identifiable {
  let id: String
  let title: String
  let durationMs: Int
  let date: String
  let transcript: String
  let status: String
}

struct VoiceData {
  let hidePreviews: Bool
  let latestTranscript: String
  let recordings: [VoiceRecording]

  static func load(defaults d: UserDefaults?) -> VoiceData {
    if let data = BooklynnWidgetGroup.snapshotPayload(kind: "voice", defaults: d) {
      let items = (data["recordings"] as? [[String: Any]] ?? []).map { item in
        VoiceRecording(
          id: (item["id"] as? String) ?? UUID().uuidString,
          title: (item["title"] as? String) ?? "Voice note",
          durationMs: (item["durationMs"] as? NSNumber)?.intValue ?? 0,
          date: (item["date"] as? String) ?? "",
          transcript: (item["transcript"] as? String) ?? "",
          status: (item["status"] as? String) ?? "empty"
        )
      }
      return VoiceData(
        hidePreviews: (data["hidePreviews"] as? Bool) ?? false,
        latestTranscript: (data["latestTranscript"] as? String) ?? "",
        recordings: items
      )
    }
    // Without an owner-validated snapshot, never expose legacy transcript text.
    return VoiceData(hidePreviews: true, latestTranscript: "", recordings: [])
  }
}

struct BookshelfSummary: Identifiable {
  let id: String
  let name: String
  let bookCount: Int
  let route: String
  let snapshot: String
  let empty: Bool
}

struct NowPlayingData {
  let title: String
  let author: String
  let narrator: String
  let subtitle: String
  let cover: String
  let route: String
  let audiobookId: String
  let isPlaying: Bool
  let buffering: Bool
  let error: String
  let positionMs: Int
  let durationMs: Int
  let remainingMs: Int
  let speed: String
  let speedValue: Double
  let chapterTitle: String
  let chapterNumber: Int
  let chapterCount: Int
  let skipBackwardMs: Int
  let skipForwardMs: Int

  var progress: Double {
    guard durationMs > 0 else { return 0 }
    return min(1, max(0, Double(positionMs) / Double(durationMs)))
  }

  static func load(defaults d: UserDefaults?, fallbackShelf: ShelfBook?) -> NowPlayingData {
    if let data = BooklynnWidgetGroup.snapshotPayload(kind: "now_playing", defaults: d) {
      return NowPlayingData(
        title: (data["title"] as? String) ?? "",
        author: (data["author"] as? String) ?? "",
        narrator: (data["narrator"] as? String) ?? "",
        subtitle: (data["subtitle"] as? String) ?? "",
        cover: (data["cover"] as? String) ?? "",
        route: (data["route"] as? String) ?? "",
        audiobookId: (data["audiobookId"] as? String) ?? "",
        isPlaying: (data["isPlaying"] as? Bool) ?? false,
        buffering: (data["buffering"] as? Bool) ?? false,
        error: (data["error"] as? String) ?? "",
        positionMs: (data["positionMs"] as? NSNumber)?.intValue ?? 0,
        durationMs: (data["durationMs"] as? NSNumber)?.intValue ?? 0,
        remainingMs: (data["remainingMs"] as? NSNumber)?.intValue ?? 0,
        speed: (data["speed"] as? String) ?? "",
        speedValue: (data["speedValue"] as? NSNumber)?.doubleValue ?? 1.0,
        chapterTitle: (data["chapterTitle"] as? String) ?? "",
        chapterNumber: (data["chapterNumber"] as? NSNumber)?.intValue ?? 0,
        chapterCount: (data["chapterCount"] as? NSNumber)?.intValue ?? 0,
        skipBackwardMs: max(1000, (data["skipBackwardMs"] as? NSNumber)?.intValue ?? 15_000),
        skipForwardMs: max(1000, (data["skipForwardMs"] as? NSNumber)?.intValue ?? 30_000)
      )
    }
    let title = d?.string(forKey: "now_playing_title") ?? ""
    let author = d?.string(forKey: "now_playing_author") ?? ""
    let duration = d?.integer(forKey: "duration_ms") ?? 0
    let position = d?.integer(forKey: "position_ms") ?? 0
    return NowPlayingData(
      title: title,
      author: author,
      narrator: d?.string(forKey: "now_playing_narrator") ?? "",
      subtitle: d?.string(forKey: "now_playing_subtitle") ?? author,
      cover: d?.string(forKey: "now_playing_cover") ?? "",
      route: d?.string(forKey: "now_playing_route") ?? (fallbackShelf?.route ?? ""),
      audiobookId: d?.string(forKey: "audiobook_id") ?? "",
      isPlaying: d?.bool(forKey: "is_playing") ?? false,
      buffering: d?.bool(forKey: "now_playing_buffering") ?? false,
      error: d?.string(forKey: "now_playing_error") ?? "",
      positionMs: position,
      durationMs: duration,
      remainingMs: max(0, duration - position),
      speed: d?.string(forKey: "now_playing_speed") ?? "",
      speedValue: d?.double(forKey: "now_playing_speed_value") ?? 1.0,
      chapterTitle: d?.string(forKey: "now_playing_chapter_title") ?? "",
      chapterNumber: d?.integer(forKey: "now_playing_chapter_number") ?? 0,
      chapterCount: d?.integer(forKey: "now_playing_chapter_count") ?? 0,
      skipBackwardMs: max(1000, d?.integer(forKey: "skip_backward_ms") ?? 15_000),
      skipForwardMs: max(1000, d?.integer(forKey: "skip_forward_ms") ?? 30_000)
    )
  }
}

struct BooklynnEntry: TimelineEntry {
  let date: Date
  let signedIn: Bool
  let darkTheme: Bool
  let nowPlaying: NowPlayingData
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
  let readerCharOffset: Int
  let readerRoute: String
  let readerCatalog: [ReaderCatalogBook]
  let readerShelfPage: Int
  let readerShelfPageCount: Int
  let readerDownloaded: Bool
  let hasReaderPageCache: Bool
  let today: TodayData
  let streak: StreakData
  let goals: GoalsData
  let calendar: CalendarData
  let voice: VoiceData
  let shelves: [BookshelfSummary]
  let preferredGoalId: String?
  let preferredShelfId: String?

  static func load(
    family: WidgetFamily? = nil,
    goalId: String? = nil,
    shelfId: String? = nil
  ) -> BooklynnEntry {
    let d = WidgetConfig.defaults
    let signedIn = BooklynnWidgetGroup.isSignedIn
    let darkTheme = (d?.string(forKey: "widget_snapshot_theme") ?? "") == "dark"

    var shelf: [ShelfBook] = []
    let shelfPayload = BooklynnWidgetGroup.snapshotPayload(kind: "shelf", defaults: d)
    var shelfItems: [[String: Any]] = []
    if let rawCatalog = d?.string(forKey: "listening_catalog"),
              let data = rawCatalog.data(using: .utf8),
              let items = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
      shelfItems = items
    } else if let books = shelfPayload?["books"] as? [[String: Any]] {
      shelfItems = books
    }
    for (idx, item) in shelfItems.enumerated() {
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

    // Complete Currently Reading catalogue: no arbitrary cap.
    var readerCatalog: [ReaderCatalogBook] = []
    if let rawReaderCatalog = d?.string(forKey: "reader_catalog"),
       let data = rawReaderCatalog.data(using: .utf8),
       let items = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
      for item in items {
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

    let readerFileId = d?.string(forKey: "reader_file_id") ?? ""
    var readerPage = max(0, d?.integer(forKey: "reader_page") ?? 0)
    var readerTotalPages = d?.integer(forKey: "reader_total_pages") ?? 0
    let savedFont = d?.double(forKey: "reader_font_size") ?? 0
    let fontSize = savedFont > 0
      ? min(Double(BooklynnReaderLayout.maxFont), max(Double(BooklynnReaderLayout.minFont), savedFont))
      : 13.5
    var rawReaderText = d?.string(forKey: "reader_text") ?? ""
    var readerPageImage = d?.string(forKey: "reader_page_image") ?? ""
    var readerCharOffset = max(0, d?.integer(forKey: "reader_char_offset") ?? 0)
    if !readerFileId.isEmpty {
      if let d,
         let savedPos = BooklynnReaderCache.savedWidgetPosition(defaults: d, fileId: readerFileId),
         let savedPage = (savedPos["page"] as? NSNumber)?.intValue,
         savedPage >= 1 {
        let savedUpdatedAtMs = (savedPos["updatedAtMs"] as? NSNumber)?.int64Value ?? 0
        let localUpdatedAtMs = Int64(d.double(forKey: "reader_updated_at_ms"))
        if savedUpdatedAtMs >= localUpdatedAtMs {
          readerPage = savedPage
          if let savedTotal = (savedPos["totalPages"] as? NSNumber)?.intValue, savedTotal > 0 {
            readerTotalPages = savedTotal
          }
          rawReaderText = ""
          readerPageImage = ""
          if readerPage != max(1, readerPage) { readerCharOffset = 0 }
          let savedOffset = (savedPos["charOffset"] as? NSNumber)?.intValue ?? 0
          if savedUpdatedAtMs > localUpdatedAtMs {
            readerCharOffset = max(0, savedOffset)
          }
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
    let nowPlaying = NowPlayingData.load(defaults: d, fallbackShelf: shelf.first)
    let effectiveTitle = nowPlaying.title.isEmpty
      ? (shelf.first?.title ?? "Start an audiobook in Booklynn")
      : nowPlaying.title
    let effectiveAuthor = nowPlaying.author.isEmpty ? (shelf.first?.author ?? "") : nowPlaying.author
    let effectiveSubtitle = nowPlaying.subtitle.isEmpty ? effectiveAuthor : nowPlaying.subtitle
    let effectiveCover = nowPlaying.cover.isEmpty ? (shelf.first?.cover ?? "") : nowPlaying.cover
    let effectiveRoute = nowPlaying.route.isEmpty ? (shelf.first?.route ?? "/audiobooks") : nowPlaying.route
    let mergedNowPlaying = NowPlayingData(
      title: effectiveTitle,
      author: effectiveAuthor,
      narrator: nowPlaying.narrator,
      subtitle: effectiveSubtitle,
      cover: effectiveCover,
      route: effectiveRoute,
      audiobookId: nowPlaying.audiobookId,
      isPlaying: nowPlaying.isPlaying,
      buffering: nowPlaying.buffering,
      error: nowPlaying.error,
      positionMs: nowPlaying.positionMs,
      durationMs: nowPlaying.durationMs,
      remainingMs: nowPlaying.remainingMs,
      speed: nowPlaying.speed,
      speedValue: nowPlaying.speedValue,
      chapterTitle: nowPlaying.chapterTitle,
      chapterNumber: nowPlaying.chapterNumber,
      chapterCount: nowPlaying.chapterCount,
      skipBackwardMs: nowPlaying.skipBackwardMs,
      skipForwardMs: nowPlaying.skipForwardMs
    )

    var shelves: [BookshelfSummary] = []
    if let payload = BooklynnWidgetGroup.snapshotPayload(kind: "bookshelf", defaults: d),
       let items = payload["shelves"] as? [[String: Any]] {
      shelves = items.compactMap { item in
        let id = (item["id"] as? String) ?? ""
        if id.isEmpty { return nil }
        return BookshelfSummary(
          id: id,
          name: (item["name"] as? String) ?? "Bookshelf",
          bookCount: (item["bookCount"] as? NSNumber)?.intValue ?? 0,
          route: (item["route"] as? String) ?? "/bookshelf/\(id)",
          snapshot: (item["snapshot"] as? String) ?? "",
          empty: (item["empty"] as? Bool) ?? true
        )
      }
    }

    return BooklynnEntry(
      date: Date(),
      signedIn: signedIn,
      darkTheme: darkTheme,
      nowPlaying: mergedNowPlaying,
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
      readerCharOffset: readerCharOffset,
      readerRoute: d?.string(forKey: "reader_route") ?? "/library",
      readerCatalog: readerCatalog,
      readerShelfPage: shelfPage,
      readerShelfPageCount: shelfPageCount,
      readerDownloaded: readerDownloaded,
      hasReaderPageCache: readerDownloaded && !readerFileId.isEmpty &&
        BooklynnReaderCache.hasContent(fileId: readerFileId, page: max(1, readerPage)),
      today: TodayData.load(defaults: d),
      streak: StreakData.load(defaults: d),
      goals: GoalsData.load(defaults: d),
      calendar: CalendarData.load(defaults: d),
      voice: VoiceData.load(defaults: d),
      shelves: shelves,
      preferredGoalId: goalId,
      preferredShelfId: shelfId
    )
  }
}

// MARK: - Timeline providers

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

#if canImport(AppIntents)
@available(iOS 17.0, *)
struct BooklynnGoalIntentProvider: AppIntentTimelineProvider {
  func placeholder(in context: Context) -> BooklynnEntry {
    BooklynnEntry.load(family: context.family)
  }

  func snapshot(for configuration: BooklynnGoalConfigurationIntent, in context: Context) async -> BooklynnEntry {
    BooklynnEntry.load(family: context.family, goalId: configuration.goal?.id)
  }

  func timeline(for configuration: BooklynnGoalConfigurationIntent, in context: Context) async -> Timeline<BooklynnEntry> {
    let entry = BooklynnEntry.load(family: context.family, goalId: configuration.goal?.id)
    let nextMidnight = Calendar.current.nextDate(
      after: Date(),
      matching: DateComponents(hour: 0, minute: 1),
      matchingPolicy: .nextTime
    ) ?? Date().addingTimeInterval(900)
    let refreshAt = min(Date().addingTimeInterval(900), nextMidnight)
    return Timeline(entries: [entry], policy: .after(refreshAt))
  }
}

@available(iOS 17.0, *)
struct BooklynnShelfIntentProvider: AppIntentTimelineProvider {
  func placeholder(in context: Context) -> BooklynnEntry {
    BooklynnEntry.load(family: context.family)
  }

  func snapshot(for configuration: BooklynnShelfConfigurationIntent, in context: Context) async -> BooklynnEntry {
    BooklynnEntry.load(family: context.family, shelfId: configuration.shelf?.id)
  }

  func timeline(for configuration: BooklynnShelfConfigurationIntent, in context: Context) async -> Timeline<BooklynnEntry> {
    let entry = BooklynnEntry.load(family: context.family, shelfId: configuration.shelf?.id)
    let nextMidnight = Calendar.current.nextDate(
      after: Date(),
      matching: DateComponents(hour: 0, minute: 1),
      matchingPolicy: .nextTime
    ) ?? Date().addingTimeInterval(900)
    let refreshAt = min(Date().addingTimeInterval(900), nextMidnight)
    return Timeline(entries: [entry], policy: .after(refreshAt))
  }
}
#endif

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
  case bookshelf = "PersonalBookshelfWidget"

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
    case .bookshelf: return "Booklynn Personal Bookshelf"
    }
  }

  var description: String {
    switch self {
    case .nowPlaying: return "Play and control your Booklynn audiobook with chapter and speed controls."
    case .shelf: return "Jump back into your recent audiobooks."
    case .reader: return "Read your Currently Reading PDF and EPUB books from the Home Screen."
    case .streak: return "Track your daily Booklynn reading streak and weekly activity."
    case .transcript: return "Quick voice recorder, recent voice notes and transcripts."
    case .todayActivity: return "Pages read, chapters listened and reading/listening time today."
    case .goals: return "Track your reading and listening goals."
    case .calendar: return "Monthly reading and listening activity calendar."
    case .bookshelf: return "Your real Booklynn bookshelf with books, decor and figurines."
    }
  }

  var families: [WidgetFamily] {
    switch self {
    case .reader:
      return [.systemMedium, .systemLarge]
    case .nowPlaying, .shelf, .streak, .transcript, .todayActivity, .goals, .calendar, .bookshelf:
      return [.systemSmall, .systemMedium, .systemLarge]
    }
  }
}

// MARK: - Shared UI helpers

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
    .clipped()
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
        .font(.system(size: 12, weight: .bold))
        .foregroundColor(WidgetConfig.peach)
      VStack(spacing: 1) {
        Circle()
          .fill(Color(red: 0.710, green: 0.663, blue: 0.875))
          .frame(width: 4, height: 4)
        Image(systemName: "sparkle")
          .font(.system(size: 7, weight: .bold))
          .foregroundColor(WidgetConfig.gold)
      }
    }
  }
}

private struct BooklynnProgressBar: View {
  let value: Double
  var color: Color = WidgetConfig.peach

  var body: some View {
    GeometryReader { geo in
      ZStack(alignment: .leading) {
        Capsule().fill(WidgetConfig.lilacTrack)
        Capsule()
          .fill(color)
          .frame(width: max(0, geo.size.width * CGFloat(min(1, max(0, value)))))
      }
    }
    .frame(height: 5)
  }
}

private struct ClayPurplePillStyle: View {
  let title: String
  var fontSize: CGFloat = 12
  var horizontalPadding: CGFloat = 12
  var height: CGFloat = 30

  var body: some View {
    Text(title)
      .font(.system(size: fontSize, weight: .bold, design: .rounded))
      .foregroundColor(.white)
      .lineLimit(1)
      .minimumScaleFactor(0.7)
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
      .overlay(Capsule().stroke(Color.white.opacity(0.5), lineWidth: 1))
      .shadow(color: WidgetConfig.purpleBottom.opacity(0.28), radius: 3, x: 0, y: 2)
  }
}

private struct ClayChipPillStyle: View {
  let title: String
  var fontSize: CGFloat = 11
  var height: CGFloat = 28
  var width: CGFloat? = nil
  var completed: Bool = false
  var dimmed: Bool = false

  var body: some View {
    Text(title)
      .font(.system(size: fontSize, weight: .bold, design: .rounded))
      .foregroundColor(WidgetConfig.inkPrimary)
      .lineLimit(1)
      .minimumScaleFactor(0.7)
      .padding(.horizontal, width == nil ? 8 : 0)
      .frame(width: width, height: height)
      .background(
        LinearGradient(
          colors: completed
            ? [Color.white, Color(red: 1.0, green: 0.976, blue: 0.933), Color(red: 0.988, green: 0.925, blue: 0.820)]
            : [WidgetConfig.chipTop, WidgetConfig.chipMid, WidgetConfig.chipBottom],
          startPoint: .top,
          endPoint: .bottom
        )
      )
      .clipShape(Capsule())
      .overlay(Capsule().stroke(Color.white, lineWidth: 1))
      .shadow(color: WidgetConfig.inkPrimary.opacity(0.10), radius: 2, x: 0, y: 2)
      .opacity(dimmed ? 0.4 : 1)
  }
}

private struct ClayWell<Content: View>: View {
  let content: Content
  init(@ViewBuilder content: () -> Content) {
    self.content = content()
  }
  var body: some View {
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
      content
    }
  }
}

private func formatClock(_ milliseconds: Int) -> String {
  let seconds = max(0, milliseconds / 1000)
  let hours = seconds / 3600
  let mins = (seconds % 3600) / 60
  let secs = seconds % 60
  if hours > 0 {
    return String(format: "%d:%02d:%02d", hours, mins, secs)
  }
  return String(format: "%02d:%02d", mins, secs)
}

private func formatShortInterval(_ milliseconds: Int) -> String {
  let seconds = max(1, milliseconds / 1000)
  if seconds % 60 == 0 && seconds >= 60 {
    return "\(seconds / 60)m"
  }
  return "\(seconds)s"
}

private func weekdayInitials() -> [String] {
  let cal = Calendar.current
  let symbols = cal.veryShortWeekdaySymbols
  let first = max(1, cal.firstWeekday)
  let startIndex = first - 1
  return (0..<7).map { symbols[(startIndex + $0) % 7] }
}

private func dateKey(_ date: Date) -> String {
  let formatter = DateFormatter()
  formatter.calendar = Calendar.current
  formatter.locale = Locale(identifier: "en_US_POSIX")
  formatter.timeZone = TimeZone.current
  formatter.dateFormat = "yyyy-MM-dd"
  return formatter.string(from: date)
}

// MARK: - Root widget view

struct BooklynnWidgetView: View {
  @Environment(\.widgetFamily) private var family
  let entry: BooklynnEntry
  let type: BooklynnWidgetType

  private var familyKey: String {
    family == .systemLarge ? "large" : (family == .systemSmall ? "small" : "medium")
  }

  var body: some View {
    if #available(iOS 17.0, *) {
      routedContent
        .containerBackground(for: .widget) {
          WidgetConfig.background(type, dark: entry.darkTheme)
        }
    } else {
      routedContent
        .padding(14)
        .background(WidgetConfig.background(type, dark: entry.darkTheme))
    }
  }

  @ViewBuilder
  private var routedContent: some View {
    if BooklynnWidgetGroup.containerURL == nil {
      // No shared container means no trusted account, snapshot or file URLs.
      // Keep a destination-specific launcher without exposing private content.
      VStack(alignment: .leading, spacing: 7) {
        Image(systemName: launcher.icon).font(.title2)
        Text(type.name.replacingOccurrences(of: "Booklynn ", with: ""))
          .font(.headline).lineLimit(2).minimumScaleFactor(0.8)
        Text("Open in Booklynn ↗").font(.caption).bold()
        Text("Live data needs shared access.").font(.caption2).lineLimit(2)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
      .widgetURL(WidgetConfig.routeURL(launcher.route))
    } else if !entry.signedIn {
      signedOutView(message: "Open Booklynn to sign in or refresh.")
        .widgetURL(WidgetConfig.routeURL("/home"))
    } else {
      content.widgetURL(WidgetConfig.routeURL(defaultRoute))
    }
  }

  private var launcher: (icon: String, route: String) {
    switch type {
    case .nowPlaying: return ("play.circle", "/audiobooks")
    case .shelf: return ("headphones", "/audiobooks")
    case .reader: return ("book", "/library")
    case .streak: return ("flame", "/reading-activity")
    case .transcript: return ("mic", "/voice-recorder")
    case .todayActivity: return ("chart.bar", "/reading-activity")
    case .goals: return ("target", "/statistics/goals")
    case .calendar: return ("calendar", "/reading-activity/calendar")
    case .bookshelf: return ("books.vertical", "/bookshelves")
    }
  }

  private var defaultRoute: String {
    if !entry.signedIn { return "/home" }
    switch type {
    case .nowPlaying:
      return entry.nowPlaying.route.isEmpty ? "/audiobooks" : entry.nowPlaying.route
    case .shelf:
      return "/audiobooks"
    case .reader:
      return entry.readerBrowsing ? "/library" : (entry.readerRoute.isEmpty ? "/library" : entry.readerRoute)
    case .streak:
      return "/reading-activity"
    case .transcript:
      return "/voice-recorder"
    case .todayActivity:
      return "/reading-activity"
    case .goals:
      return "/statistics/goals"
    case .calendar:
      return "/reading-activity/calendar"
    case .bookshelf:
      if let shelf = selectedShelf {
        return shelf.route.isEmpty ? "/bookshelves" : shelf.route
      }
      return "/bookshelves"
    }
  }

  private var selectedShelf: BookshelfSummary? {
    if let preferred = entry.preferredShelfId,
       let match = entry.shelves.first(where: { $0.id == preferred }) {
      return match
    }
    return entry.shelves.first
  }

  @ViewBuilder
  private var content: some View {
    switch type {
    case .nowPlaying:
      nowPlayingView
    case .shelf:
      shelfView
    case .reader:
      readerView
    case .streak:
      streakView
    case .transcript:
      transcriptView
    case .todayActivity:
      todayActivityView
    case .goals:
      goalsView
    case .calendar:
      calendarView
    case .bookshelf:
      bookshelfView
    }
  }

  // MARK: - 1. Audiobook Player

  @ViewBuilder
  private var nowPlayingView: some View {
    if !entry.signedIn {
      signedOutView(message: "Sign in to Booklynn to listen.")
    } else {
      let np = entry.nowPlaying
      let hasBook = !np.title.isEmpty && !np.title.hasPrefix("Start an audiobook")
      Group {
        if !hasBook {
          VStack(spacing: 8) {
            BooklynnSparklesView()
            Text("No audiobook yet")
              .font(.system(size: 13.5, weight: .bold, design: .rounded))
              .foregroundColor(WidgetConfig.inkPrimary)
            Text("Start an audiobook in Booklynn.")
              .font(.system(size: 11, weight: .medium, design: .rounded))
              .foregroundColor(WidgetConfig.inkMuted)
              .multilineTextAlignment(.center)
            openPlayerLink(title: "Open audiobooks", route: "/audiobooks")
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if !np.error.isEmpty {
          VStack(alignment: .leading, spacing: 8) {
            headerTitle("Playback error")
            BooklynnCoverView(coverPath: np.cover, fallbackIcon: "exclamationmark.triangle.fill", size: CGSize(width: 42, height: 42), cornerRadius: 10)
            Text(np.error)
              .font(.system(size: 11, weight: .medium, design: .rounded))
              .foregroundColor(WidgetConfig.inkSecondary)
              .lineLimit(3)
            openPlayerLink(title: "Open audiobook player", route: np.route.isEmpty ? "/audiobooks" : np.route)
          }
        } else if family == .systemSmall {
          VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
              BooklynnCoverView(coverPath: np.cover, fallbackIcon: "headphones", size: CGSize(width: 40, height: 40), cornerRadius: 10)
              Spacer(minLength: 0)
              stateBadge(np)
            }
            Text(np.title)
              .font(.system(size: 12.5, weight: .bold, design: .rounded))
              .foregroundColor(WidgetConfig.inkPrimary)
              .lineLimit(2)
            if !np.chapterTitle.isEmpty || np.chapterNumber > 0 {
              Text(chapterLabel(np))
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundColor(WidgetConfig.inkSecondary)
                .lineLimit(1)
            }
            if np.durationMs > 0 {
              BooklynnProgressBar(value: np.progress)
            }
            Spacer(minLength: 0)
            audioControl(route: np.route, command: "toggle", title: np.isPlaying ? "Pause" : "Play", primary: true, fullWidth: true)
          }
        } else if family == .systemMedium {
          HStack(spacing: 12) {
            BooklynnCoverView(coverPath: np.cover, fallbackIcon: "headphones", size: CGSize(width: 64, height: 64), cornerRadius: 12)
            VStack(alignment: .leading, spacing: 3) {
              HStack {
                Text(np.title)
                  .font(.system(size: 13.5, weight: .bold, design: .rounded))
                  .foregroundColor(WidgetConfig.inkPrimary)
                  .lineLimit(1)
                Spacer(minLength: 4)
                stateBadge(np)
              }
              Text(metadataLine(np))
                .font(.system(size: 10.5, weight: .medium, design: .rounded))
                .foregroundColor(WidgetConfig.inkSecondary)
                .lineLimit(1)
              if !np.chapterTitle.isEmpty || np.chapterNumber > 0 {
                Text(chapterLabel(np))
                  .font(.system(size: 10, weight: .semibold, design: .rounded))
                  .foregroundColor(WidgetConfig.inkSecondary)
                  .lineLimit(1)
              }
              BooklynnProgressBar(value: np.progress)
              HStack {
                Text("\(formatClock(np.positionMs)) / \(formatClock(np.durationMs))")
                  .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                  .foregroundColor(WidgetConfig.inkMuted)
                Spacer()
                if !np.speed.isEmpty {
                  Text(np.speed)
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .foregroundColor(WidgetConfig.inkSecondary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(WidgetConfig.peachBadge)
                    .clipShape(Capsule())
                }
              }
              HStack(spacing: 6) {
                audioControl(route: np.route, command: "rewind", title: "−\(formatShortInterval(np.skipBackwardMs))", primary: false)
                audioControl(route: np.route, command: "toggle", title: np.isPlaying ? "Pause" : "Play", primary: true)
                audioControl(route: np.route, command: "forward", title: "+\(formatShortInterval(np.skipForwardMs))", primary: false)
              }
            }
          }
        } else {
          VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
              BooklynnCoverView(coverPath: np.cover, fallbackIcon: "headphones", size: CGSize(width: 88, height: 88), cornerRadius: 16)
              VStack(alignment: .leading, spacing: 3) {
                HStack {
                  Text(np.isPlaying ? "NOW PLAYING" : "PAUSED")
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .foregroundColor(WidgetConfig.purpleMid)
                  Spacer(minLength: 0)
                  stateBadge(np)
                }
                Text(np.title)
                  .font(.system(size: 15, weight: .bold, design: .rounded))
                  .foregroundColor(WidgetConfig.inkHeading)
                  .lineLimit(2)
                Text(np.author.isEmpty ? "Booklynn Audiobook" : np.author)
                  .font(.system(size: 11.5, weight: .medium, design: .rounded))
                  .foregroundColor(WidgetConfig.inkSecondary)
                  .lineLimit(1)
                if !np.narrator.isEmpty {
                  Text("Narrated by \(np.narrator)")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundColor(WidgetConfig.inkMuted)
                    .lineLimit(1)
                }
              }
            }
            if !np.chapterTitle.isEmpty || np.chapterNumber > 0 {
              Text(chapterLabel(np))
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundColor(WidgetConfig.inkSecondary)
                .lineLimit(1)
            }
            BooklynnProgressBar(value: np.progress)
            HStack {
              Text("\(formatClock(np.positionMs)) / \(formatClock(np.durationMs))")
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundColor(WidgetConfig.inkMuted)
              Spacer()
              Text("\(formatClock(np.remainingMs)) left")
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundColor(WidgetConfig.inkMuted)
            }
            HStack(spacing: 6) {
              if np.chapterCount > 1 {
                audioControl(route: np.route, command: "previousChapter", title: "⏮", primary: false, width: 44)
              }
              audioControl(route: np.route, command: "rewind", title: "−\(formatShortInterval(np.skipBackwardMs))", primary: false)
              audioControl(route: np.route, command: "toggle", title: np.isPlaying ? "Pause" : "Play", primary: true, fullWidth: true)
              audioControl(route: np.route, command: "forward", title: "+\(formatShortInterval(np.skipForwardMs))", primary: false)
              if np.chapterCount > 1 {
                audioControl(route: np.route, command: "nextChapter", title: "⏭", primary: false, width: 44)
              }
            }
            HStack(spacing: 8) {
              audioControl(route: np.route, command: "speedDown", title: "Speed −", primary: false)
              Text(np.speed.isEmpty ? "1×" : np.speed)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundColor(WidgetConfig.inkPrimary)
              audioControl(route: np.route, command: "speedUp", title: "Speed +", primary: false)
              Spacer(minLength: 0)
              openPlayerLink(title: "Player", route: np.route.isEmpty ? "/audiobooks" : np.route)
            }
            if !entry.shelf.isEmpty {
              Text("Recent audiobooks")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundColor(WidgetConfig.inkMuted)
              HStack(spacing: 8) {
                ForEach(entry.shelf.prefix(4)) { book in
                  Link(destination: WidgetConfig.routeURL(book.route.isEmpty ? "/audiobooks" : book.route)) {
                    VStack(spacing: 2) {
                      BooklynnCoverView(coverPath: book.cover, fallbackIcon: "headphones", size: CGSize(width: 32, height: 32), cornerRadius: 8)
                      Text(book.title)
                        .font(.system(size: 8.5, weight: .semibold, design: .rounded))
                        .foregroundColor(WidgetConfig.inkSecondary)
                        .lineLimit(1)
                        .frame(maxWidth: 56)
                    }
                  }
                  .accessibilityLabel("Open \(book.title)")
                }
                Spacer(minLength: 0)
              }
            }
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
      }
      .foregroundColor(WidgetConfig.inkPrimary)
    }
  }

  private func stateBadge(_ np: NowPlayingData) -> some View {
    let label = np.buffering ? "Buffering" : (np.isPlaying ? "Playing" : "Paused")
    return Text(label)
      .font(.system(size: 8.5, weight: .bold, design: .rounded))
      .foregroundColor(np.buffering ? WidgetConfig.inkSecondary : (np.isPlaying ? WidgetConfig.purpleMid : WidgetConfig.inkMuted))
      .padding(.horizontal, 5)
      .padding(.vertical, 2)
      .background(Color.white.opacity(0.75))
      .clipShape(Capsule())
      .accessibilityLabel("Playback state: \(label)")
  }

  private func metadataLine(_ np: NowPlayingData) -> String {
    var parts: [String] = []
    if !np.author.isEmpty { parts.append(np.author) }
    if !np.narrator.isEmpty { parts.append("Narrated by \(np.narrator)") }
    if parts.isEmpty { parts.append(np.subtitle.isEmpty ? "Booklynn Audiobook" : np.subtitle) }
    return parts.joined(separator: " · ")
  }

  private func chapterLabel(_ np: NowPlayingData) -> String {
    var prefix = "Chapter"
    if np.chapterNumber > 0 {
      prefix = np.chapterCount > 0
        ? "Ch. \(np.chapterNumber)/\(np.chapterCount)"
        : "Ch. \(np.chapterNumber)"
    }
    if np.chapterTitle.isEmpty { return prefix }
    return "\(prefix) · \(np.chapterTitle)"
  }

  private func openPlayerLink(title: String, route: String) -> some View {
    Link(destination: WidgetConfig.routeURL(route)) {
      ClayPurplePillStyle(title: title, fontSize: 11.5, height: 30)
    }
    .accessibilityLabel(title)
  }

  // MARK: - 2. Audiobook Listening Shelf (preserved)

  @ViewBuilder
  private var shelfView: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 6) {
        BooklynnSparklesView()
        Text("Listening shelf")
          .font(.system(size: 13, weight: .bold, design: .rounded))
          .foregroundColor(WidgetConfig.inkPrimary)
          .lineLimit(1)
        Spacer(minLength: 0)
      }
      ClayWell {
        if !entry.signedIn {
          wellMessage("Sign in to Booklynn to see your audiobooks.")
        } else if entry.shelf.isEmpty {
          wellMessage("Audiobooks you start will appear here.")
        } else {
          let maxCount = family == .systemLarge ? 8 : (family == .systemSmall ? 2 : 4)
          let columnsCount = family == .systemSmall ? 2 : 4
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
            if family == .systemLarge {
              Link(destination: WidgetConfig.routeURL("/audiobooks")) {
                ClayPurplePillStyle(title: "Continue listening", fontSize: 12, horizontalPadding: 16, height: 30)
              }
            }
          }
          .padding(8)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
  }

  private func wellMessage(_ text: String) -> some View {
    Text(text)
      .font(.system(size: 11.5, weight: .medium, design: .rounded))
      .foregroundColor(WidgetConfig.inkMuted)
      .multilineTextAlignment(.center)
      .padding(10)
  }

  @ViewBuilder
  private func shelfBookCard(book: ShelfBook, compact: Bool) -> some View {
    let activeMatch = entry.nowPlaying.isPlaying &&
      entry.nowPlaying.route.components(separatedBy: "?").first == book.route.components(separatedBy: "?").first &&
      !entry.nowPlaying.route.isEmpty
    let card = VStack(spacing: 4) {
      BooklynnCoverView(
        coverPath: book.cover,
        fallbackIcon: "headphones",
        size: CGSize(width: compact ? 42 : 48, height: compact ? 42 : 52),
        cornerRadius: 8
      )
      Text(activeMatch ? "❚❚ \(book.title)" : book.title)
        .font(.system(size: 9.5, weight: .bold, design: .rounded))
        .foregroundColor(WidgetConfig.inkPrimary)
        .lineLimit(1)
    }
    .padding(5)
    .frame(maxWidth: .infinity)
    .background(
      RoundedRectangle(cornerRadius: 12, style: .continuous)
        .fill(LinearGradient(colors: [WidgetConfig.parchmentTop, WidgetConfig.parchmentMid], startPoint: .top, endPoint: .bottom))
    )
    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.white, lineWidth: 1))
    .accessibilityLabel("\(book.title)\(book.author.isEmpty ? "" : ", \(book.author)")")
    if #available(iOS 17.0, *),
       book.route.hasPrefix("/audiobooks/") || book.route.hasPrefix("/listen/") {
      Button(intent: BooklynnAudioControlIntent(route: book.route, command: "toggle", bookTitle: book.title, bookAuthor: book.author)) {
        card
      }
      .buttonStyle(.plain)
    } else {
      Link(destination: WidgetConfig.routeURL(book.route.isEmpty ? "/audiobooks" : book.route)) { card }
    }
  }

  // MARK: - 3. Currently Reading (PDF & EPUB)

  @ViewBuilder
  private var readerView: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 6) {
        BooklynnSparklesView()
        Text("Currently reading")
          .font(.system(size: 13.5, weight: .bold, design: .rounded))
          .foregroundColor(WidgetConfig.inkHeading)
          .lineLimit(1)
        Spacer(minLength: 0)
      }
      if !entry.signedIn {
        ClayWell { wellMessage("Sign in to Booklynn to see your Currently Reading books.") }
      } else {
        let pillLabel = entry.readerBrowsing
          ? (entry.readerCatalog.isEmpty ? "Currently reading" : "Currently reading · \(entry.readerCatalog.count)")
          : "‹  \(entry.readerTitle)"
        if #available(iOS 17.0, *) {
          if !entry.readerCatalog.isEmpty || !entry.readerBrowsing {
            Button(intent: BooklynnReaderBrowseShelfIntent(browse: !entry.readerBrowsing)) {
              ClayPurplePillStyle(title: pillLabel, fontSize: 12, horizontalPadding: 12, height: 28)
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(entry.readerBrowsing ? "Show the selected book" : "Show Currently Reading books")
          } else {
            Link(destination: WidgetConfig.routeURL("/library")) {
              ClayPurplePillStyle(title: pillLabel, fontSize: 12, horizontalPadding: 12, height: 28)
                .frame(maxWidth: .infinity)
            }
          }
        } else {
          Link(destination: WidgetConfig.routeURL(entry.readerRoute.isEmpty ? "/library" : entry.readerRoute)) {
            ClayPurplePillStyle(title: pillLabel, fontSize: 12, horizontalPadding: 12, height: 28)
              .frame(maxWidth: .infinity)
          }
        }
        if entry.readerBrowsing {
          if entry.readerCatalog.isEmpty {
            ClayWell { wellMessage("Books marked Currently Reading will appear here.") }
              .frame(maxWidth: .infinity, maxHeight: .infinity)
          } else {
            readerShelfGrid
          }
        } else {
          activeReaderContent
        }
      }
    }
  }

  private var readerBooksPerPage: Int {
    family == .systemLarge ? 6 : 3
  }

  @ViewBuilder
  private var readerShelfGrid: some View {
    let booksPerPage = readerBooksPerPage
    let start = min(max(0, (entry.readerShelfPage - 1) * booksPerPage), max(0, entry.readerCatalog.count - 1))
    let books = Array(entry.readerCatalog[start..<min(start + booksPerPage, entry.readerCatalog.count)])
    let columnsCount = family == .systemLarge ? (books.count > 4 ? 3 : 2) : (books.count >= 3 ? 3 : 2)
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
            ClayChipPillStyle(title: "‹", fontSize: 16, height: 26, width: 40, dimmed: entry.readerShelfPage <= 1)
          }
          .buttonStyle(.plain)
          .disabled(entry.readerShelfPage <= 1)
          .accessibilityLabel("Previous shelf page")
        }
        Spacer(minLength: 0)
        Text("\(entry.readerShelfPage) / \(entry.readerShelfPageCount)")
          .font(.system(size: 10.5, weight: .bold, design: .rounded))
          .foregroundColor(WidgetConfig.inkMuted)
        Spacer(minLength: 0)
        if #available(iOS 17.0, *) {
          Button(intent: BooklynnReaderShelfPageIntent(step: 1, pageSize: booksPerPage)) {
            ClayChipPillStyle(title: "›", fontSize: 16, height: 26, width: 40, dimmed: entry.readerShelfPage >= entry.readerShelfPageCount)
          }
          .buttonStyle(.plain)
          .disabled(entry.readerShelfPage >= entry.readerShelfPageCount)
          .accessibilityLabel("Next shelf page")
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  @ViewBuilder
  private func readerBookCard(_ book: ReaderCatalogBook, compactGrid: Bool = false) -> some View {
    let coverSize = CGSize(
      width: compactGrid ? 40 : 52,
      height: family == .systemLarge ? (compactGrid ? 54 : 66) : (compactGrid ? 40 : 44)
    )
    let subtitle = !book.downloaded
      ? "Download in Booklynn"
      : (book.page > 0
        ? (book.totalPages > 0 ? "\(book.format) · \(book.page)/\(book.totalPages)" : "\(book.format) · p.\(book.page)")
        : book.format)
    let card = VStack(spacing: 4) {
      ZStack(alignment: .topTrailing) {
        BooklynnCoverView(coverPath: book.cover, fallbackIcon: "book.closed.fill", size: coverSize, cornerRadius: 8)
        Text(book.format.uppercased())
          .font(.system(size: 7, weight: .heavy, design: .rounded))
          .foregroundColor(.white)
          .padding(.horizontal, 4)
          .padding(.vertical, 1)
          .background(WidgetConfig.purpleMid)
          .clipShape(Capsule())
          .padding(3)
      }
      Text(book.title)
        .font(.system(size: compactGrid ? 9.5 : 10, weight: .bold, design: .rounded))
        .foregroundColor(WidgetConfig.inkPrimary)
        .lineLimit(1)
      Text(subtitle)
        .font(.system(size: 8.5, weight: .semibold, design: .rounded))
        .foregroundColor(WidgetConfig.inkMuted)
        .lineLimit(1)
    }
    .padding(6)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(
      RoundedRectangle(cornerRadius: 14, style: .continuous)
        .fill(LinearGradient(colors: [WidgetConfig.parchmentTop, WidgetConfig.parchmentMid, WidgetConfig.parchmentBottom], startPoint: .top, endPoint: .bottom))
    )
    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white, lineWidth: 1))
    .accessibilityLabel("\(book.title), \(subtitle)")
    if #available(iOS 17.0, *) {
      Button(intent: BooklynnReaderSelectBookIntent(fileId: book.fileId)) { card }
        .buttonStyle(.plain)
    } else {
      Link(destination: WidgetConfig.routeURL(book.route.isEmpty ? "/library" : book.route)) { card }
    }
  }

  @ViewBuilder
  private var activeReaderContent: some View {
    let readerRoute = entry.readerRoute.isEmpty ? "/library" : entry.readerRoute
    if !entry.readerDownloaded {
      ClayWell {
        VStack(spacing: 6) {
          Text("Download in Booklynn to read here.")
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .foregroundColor(WidgetConfig.inkMuted)
            .multilineTextAlignment(.center)
          Text(entry.readerTitle)
            .font(.system(size: 11, weight: .bold, design: .rounded))
            .foregroundColor(WidgetConfig.inkPrimary)
            .lineLimit(1)
        }
        .padding(12)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      readerNavigationBar
    } else {
      Link(destination: WidgetConfig.routeURL(readerRoute)) {
        ZStack(alignment: .topLeading) {
          RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(LinearGradient(colors: [WidgetConfig.paperTop, WidgetConfig.paperMid, WidgetConfig.paperBottom], startPoint: .top, endPoint: .bottom))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color(red: 0.918, green: 0.890, blue: 0.816), lineWidth: 1))
          if !entry.readerPageImage.isEmpty,
             let imageURL = BooklynnWidgetGroup.coverFileURL(relativePath: entry.readerPageImage),
             let pageImage = UIImage(contentsOfFile: imageURL.path) {
            VStack(spacing: 2) {
              Image(uiImage: pageImage)
                .resizable()
                .scaledToFit()
                .padding(6)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
              Text("Scanned page · open in Booklynn to read or OCR")
                .font(.system(size: 8.5, weight: .medium, design: .rounded))
                .foregroundColor(WidgetConfig.inkMuted)
            }
          } else {
            let metrics = BooklynnReaderLayout.metrics(family: familyKey)
            let display = BooklynnReaderLayout.displayText(
              text: entry.readerText,
              fontSize: CGFloat(entry.readerFontSize),
              size: metrics,
              offset: entry.readerCharOffset
            )
            Group {
              if display.isEmpty {
                Text("Open Booklynn to continue reading \(entry.readerTitle).")
                  .font(.system(size: 12, weight: .medium, design: .rounded))
                  .foregroundColor(WidgetConfig.inkMuted)
              } else {
                Text(display)
                  .font(.system(size: CGFloat(entry.readerFontSize), weight: .regular, design: .serif))
                  .foregroundColor(Color(red: 0.090, green: 0.078, blue: 0.114))
                  .lineSpacing(3.5)
                  .multilineTextAlignment(.leading)
                  .minimumScaleFactor(1.0)
              }
            }
            .padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .clipped()
          }
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .accessibilityLabel("Read \(entry.readerTitle). Open in Booklynn at page \(entry.readerPage).")
      readerNavigationBar
    }
  }

  @ViewBuilder
  private var readerNavigationBar: some View {
    let isImagePage = !entry.readerPageImage.isEmpty
    let canTurn = entry.readerDownloaded && (entry.readerPage > 0 || entry.hasReaderPageCache)
    let canAdjustFont = entry.readerDownloaded && !isImagePage && !entry.readerText.isEmpty && entry.readerPageImage.isEmpty
    let statusText: String = {
      if !entry.readerDownloaded { return "Not downloaded" }
      if isImagePage && entry.readerTotalPages > 0 && entry.readerPage > 0 {
        return "\(entry.readerPage) / \(entry.readerTotalPages) · Image"
      }
      if entry.readerTotalPages > 0 && entry.readerPage > 0 {
        return "\(entry.readerFormat) · \(entry.readerPage) / \(entry.readerTotalPages)"
      }
      if entry.readerPage > 0 { return "Page \(entry.readerPage)" }
      return entry.readerFormat
    }()
    HStack(spacing: 5) {
      if #available(iOS 17.0, *) {
        Button(intent: BooklynnReaderTurnIntent(step: -1, family: familyKey)) {
          ClayChipPillStyle(title: "‹", fontSize: 17, height: 30, width: 42, dimmed: !canTurn)
        }
        .buttonStyle(.plain)
        .disabled(!canTurn)
        .accessibilityLabel("Previous screen")
      }
      if #available(iOS 17.0, *), canAdjustFont {
        Button(intent: BooklynnReaderFontIntent(delta: -1)) {
          ClayChipPillStyle(title: "A−", fontSize: 11, height: 30, width: 36, dimmed: entry.readerFontSize <= Double(BooklynnReaderLayout.minFont))
        }
        .buttonStyle(.plain)
        .disabled(entry.readerFontSize <= Double(BooklynnReaderLayout.minFont))
        .accessibilityLabel("Decrease font size")
      }
      Text(statusText)
        .font(.system(size: 10.5, weight: .bold, design: .rounded))
        .foregroundColor(WidgetConfig.inkMuted)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity)
      if #available(iOS 17.0, *), canAdjustFont {
        Button(intent: BooklynnReaderFontIntent(delta: 1)) {
          ClayChipPillStyle(title: "A+", fontSize: 11, height: 30, width: 36, dimmed: entry.readerFontSize >= Double(BooklynnReaderLayout.maxFont))
        }
        .buttonStyle(.plain)
        .disabled(entry.readerFontSize >= Double(BooklynnReaderLayout.maxFont))
        .accessibilityLabel("Increase font size")
      }
      if #available(iOS 17.0, *) {
        Button(intent: BooklynnReaderTurnIntent(step: 1, family: familyKey)) {
          ClayChipPillStyle(title: "›", fontSize: 17, height: 30, width: 42, dimmed: !canTurn)
        }
        .buttonStyle(.plain)
        .disabled(!canTurn)
        .accessibilityLabel("Next screen")
      }
    }
  }

  // MARK: - 4. Reading Streak

  private var streakData: StreakData { entry.streak }

  @ViewBuilder
  private var streakView: some View {
    if !entry.signedIn {
      signedOutView(message: "Sign in to track your reading streak.")
    } else if streakData.availability == "unavailable" && streakData.current == 0 && streakData.week.isEmpty {
      VStack(spacing: 8) {
        headerTitle("Reading streak")
        Text("Streak data is not available yet.")
          .font(.system(size: 11.5, weight: .medium, design: .rounded))
          .foregroundColor(WidgetConfig.inkMuted)
          .multilineTextAlignment(.center)
        openReadingActivityLink()
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else if family == .systemSmall {
      VStack(spacing: 5) {
        HStack(spacing: 5) {
          Image(systemName: "flame.fill")
            .font(.system(size: 14, weight: .bold))
            .foregroundColor(WidgetConfig.peach)
          Text("Streak")
            .font(.system(size: 12.5, weight: .bold, design: .rounded))
            .foregroundColor(WidgetConfig.inkPrimary)
        }
        Spacer(minLength: 0)
        Text("\(streakData.current)")
          .font(.system(size: 30, weight: .bold, design: .rounded))
          .foregroundColor(WidgetConfig.inkHeading)
          .minimumScaleFactor(0.6)
        Text(streakData.current == 1 ? "day" : "days")
          .font(.system(size: 10.5, weight: .semibold, design: .rounded))
          .foregroundColor(WidgetConfig.inkSecondary)
        Spacer(minLength: 0)
        weekStrip(dotSize: 8)
        Text("Longest \(streakData.longest)d")
          .font(.system(size: 9.5, weight: .semibold, design: .rounded))
          .foregroundColor(WidgetConfig.inkMuted)
        ClayChipPillStyle(
          title: streakData.todayQualified ? "Today qualified" : "Read today to keep it",
          fontSize: 9.5,
          height: 26,
          completed: streakData.todayQualified
        )
        .frame(maxWidth: .infinity)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else if family == .systemMedium {
      VStack(alignment: .leading, spacing: 8) {
        headerTitle("Reading streak")
        HStack(spacing: 10) {
          streakStat(label: "Current", value: "\(streakData.current)d")
          streakStat(label: "Longest", value: "\(streakData.longest)d")
          streakStat(label: "Total", value: "\(streakData.totalActiveDays)d")
        }
        weekStrip(dotSize: 12, showLetters: true)
        HStack {
          Text(streakData.todayQualified
            ? "Today's reading goal qualified"
            : "Read today to keep your streak alive")
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .foregroundColor(WidgetConfig.inkSecondary)
            .lineLimit(1)
          Spacer(minLength: 0)
          if !streakData.lastActiveDate.isEmpty {
            Text("Last \(streakData.lastActiveDate)")
              .font(.system(size: 8.5, weight: .medium, design: .rounded))
              .foregroundColor(WidgetConfig.inkMuted)
              .lineLimit(1)
          }
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    } else {
      VStack(alignment: .leading, spacing: 8) {
        headerTitle("Reading streak")
        HStack(spacing: 8) {
          streakStat(label: "Current", value: "\(streakData.current)d")
          streakStat(label: "Longest", value: "\(streakData.longest)d")
          streakStat(label: "Active days", value: "\(streakData.totalActiveDays)")
        }
        weekStrip(dotSize: 14, showLetters: true)
        Text("Monthly consistency")
          .font(.system(size: 10.5, weight: .bold, design: .rounded))
          .foregroundColor(WidgetConfig.inkMuted)
        monthConsistencyGrid()
        Spacer(minLength: 0)
        Text(streakData.todayQualified
          ? "Today is qualified. Keep the momentum going."
          : "No qualifying reading yet today.")
          .font(.system(size: 10.5, weight: .semibold, design: .rounded))
          .foregroundColor(WidgetConfig.inkSecondary)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
  }

  private func streakStat(label: String, value: String) -> some View {
    VStack(spacing: 1) {
      Text(value)
        .font(.system(size: 16, weight: .bold, design: .rounded))
        .foregroundColor(WidgetConfig.inkPrimary)
        .minimumScaleFactor(0.7)
        .lineLimit(1)
      Text(label)
        .font(.system(size: 8.5, weight: .semibold, design: .rounded))
        .foregroundColor(WidgetConfig.inkSecondary)
        .lineLimit(1)
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, 5)
    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.7)))
  }

  @ViewBuilder
  private func weekStrip(dotSize: CGFloat, showLetters: Bool = false) -> some View {
    let days = streakData.week
    HStack(spacing: 4) {
      ForEach(days) { day in
        VStack(spacing: 2) {
          ZStack {
            Circle()
              .fill(day.active ? WidgetConfig.purpleMid : Color.clear)
              .frame(width: dotSize, height: dotSize)
            Circle()
              .stroke(day.active ? WidgetConfig.purpleMid : WidgetConfig.lilacTrack, lineWidth: 1.5)
              .frame(width: dotSize, height: dotSize)
            if day.today {
              Circle()
                .stroke(WidgetConfig.peach, lineWidth: 1.5)
                .frame(width: dotSize + 4, height: dotSize + 4)
            }
          }
          if showLetters, let weekday = weekdayLetter(for: day.date) {
            Text(weekday)
              .font(.system(size: 8, weight: .semibold, design: .rounded))
              .foregroundColor(WidgetConfig.inkMuted)
          }
        }
        .frame(maxWidth: .infinity)
        .accessibilityLabel("\(day.date): \(day.active ? "active" : "no activity")\(day.today ? ", today" : "")")
      }
    }
  }

  private func weekdayLetter(for key: String) -> String? {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyy-MM-dd"
    guard let date = formatter.date(from: key) else { return nil }
    let symbols = Calendar.current.veryShortWeekdaySymbols
    let index = Calendar.current.component(.weekday, from: date) - 1
    return symbols.indices.contains(index) ? symbols[index] : nil
  }

  @ViewBuilder
  private func monthConsistencyGrid() -> some View {
    let now = Date()
    let cal = Calendar.current
    let firstWeekday = max(1, cal.firstWeekday)
    let weekday = cal.component(.weekday, from: now)
    let leading = (weekday - firstWeekday + 7) % 7
    let days = cal.range(of: .day, in: .month, for: now)?.count ?? 30
    let cells = Array(repeating: 0, count: leading) + Array(1...max(1, days))
    let columns = Array(repeating: GridItem(.flexible(), spacing: 3), count: 7)
    LazyVGrid(columns: columns, spacing: 3) {
      ForEach(Array(cells.enumerated()), id: \.offset) { _, value in
        if value == 0 {
          Color.clear.frame(height: 10)
        } else {
          let dayDate = cal.date(from: DateComponents(
            year: cal.component(.year, from: now),
            month: cal.component(.month, from: now),
            day: value
          )) ?? now
          let active = streakData.monthActiveDates.contains(dateKey(dayDate))
          RoundedRectangle(cornerRadius: 3)
            .fill(active ? WidgetConfig.purpleMid : WidgetConfig.lilacTrack.opacity(0.55))
            .frame(height: 10)
        }
      }
    }
  }

  private func openReadingActivityLink() -> some View {
    Link(destination: WidgetConfig.routeURL("/reading-activity")) {
      ClayPurplePillStyle(title: "Open Reading Activity", fontSize: 11, height: 28)
    }
  }

  // MARK: - 5. Today's Activity

  @ViewBuilder
  private var todayActivityView: some View {
    if !entry.signedIn {
      signedOutView(message: "Sign in to view today's activity.")
    } else if entry.today.availability == "unavailable" {
      VStack(spacing: 8) {
        headerTitle("Today's activity")
        Text("Today's statistics are not available yet.")
          .font(.system(size: 11.5, weight: .medium, design: .rounded))
          .foregroundColor(WidgetConfig.inkMuted)
          .multilineTextAlignment(.center)
        Link(destination: WidgetConfig.routeURL("/reading-activity")) {
          ClayPurplePillStyle(title: "Open Reading Activity", fontSize: 11, height: 28)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else {
      let data = entry.today
      VStack(alignment: .leading, spacing: 6) {
        HStack(spacing: 5) {
          BooklynnSparklesView()
          Text("Today's activity")
            .font(.system(size: 12.5, weight: .bold, design: .rounded))
            .foregroundColor(WidgetConfig.inkPrimary)
            .lineLimit(1)
          Spacer(minLength: 0)
          if data.availability == "stale" {
            Text("Cached")
              .font(.system(size: 8, weight: .bold, design: .rounded))
              .foregroundColor(WidgetConfig.inkMuted)
              .padding(.horizontal, 5)
              .padding(.vertical, 1)
              .background(WidgetConfig.lilacTrack.opacity(0.6))
              .clipShape(Capsule())
          }
        }
        if family == .systemSmall {
          VStack(alignment: .leading, spacing: 4) {
            metricLinkRow(icon: "book.fill", label: "Pages read", value: "\(data.pagesRead)", route: "/reading-activity")
            metricLinkRow(icon: "headphones", label: "Chapters heard", value: "\(data.chaptersListened)", route: "/reading-activity")
            metricLinkRow(icon: "clock.fill", label: "Reading", value: "\(data.readingMinutes)m", route: "/reading-activity")
            metricLinkRow(icon: "waveform", label: "Listening", value: "\(data.listeningMinutes)m", route: "/reading-activity")
            dailyGoalCompact(data)
          }
        } else if family == .systemMedium {
          HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
              Text("Reading")
                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                .foregroundColor(WidgetConfig.purpleMid)
              statLine("Pages", "\(data.pagesRead)")
              statLine("Chapters", "\(data.chaptersRead)")
              statLine("Time", "\(data.readingMinutes)m")
            }
            .padding(7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.72)))
            VStack(alignment: .leading, spacing: 4) {
              Text("Listening")
                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                .foregroundColor(WidgetConfig.peach)
              statLine("Chapters", "\(data.chaptersListened)")
              statLine("Time", "\(data.listeningMinutes)m")
              statLine("Finished", "\(data.booksCompleted)")
            }
            .padding(7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.72)))
          }
          dailyGoalCompact(data)
          if data.week.contains(where: { $0.readingMinutes > 0 || $0.listeningMinutes > 0 }) {
            weekActivityChart(data, height: 24)
          }
          if data.previousAvailable {
            Text(comparisonText(data))
              .font(.system(size: 9, weight: .semibold, design: .rounded))
              .foregroundColor(WidgetConfig.inkMuted)
              .lineLimit(1)
          }
        } else {
          HStack(spacing: 6) {
            metricTile("Pages", "\(data.pagesRead)")
            metricTile("Chapters read", "\(data.chaptersRead)")
            metricTile("Chapters heard", "\(data.chaptersListened)")
            metricTile("Reading", "\(data.readingMinutes)m")
            metricTile("Listening", "\(data.listeningMinutes)m")
            metricTile("Finished", "\(data.booksCompleted)")
          }
          dailyGoalCompact(data)
          HStack(alignment: .bottom, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
              Text("Last 7 days")
                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                .foregroundColor(WidgetConfig.inkMuted)
              weekActivityChart(data, height: 42, showLegend: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 3) {
              Text("Active time")
                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                .foregroundColor(WidgetConfig.inkMuted)
              Text("\(data.totalActiveMinutes) min")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundColor(WidgetConfig.inkPrimary)
              Text("Reading \(data.readingMinutes)m · Listening \(data.listeningMinutes)m")
                .font(.system(size: 9, weight: .semibold, design: .rounded))
                .foregroundColor(WidgetConfig.inkSecondary)
              if data.previousAvailable {
                Text(comparisonText(data))
                  .font(.system(size: 8.5, weight: .medium, design: .rounded))
                  .foregroundColor(WidgetConfig.inkMuted)
              }
            }
            .frame(width: 140, alignment: .leading)
          }
          if !data.booksAccessed.isEmpty {
            Text("Accessed today: \(data.booksAccessed.prefix(3).joined(separator: ", "))")
              .font(.system(size: 9, weight: .medium, design: .rounded))
              .foregroundColor(WidgetConfig.inkSecondary)
              .lineLimit(1)
          }
          Spacer(minLength: 0)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
  }

  private func metricLinkRow(icon: String, label: String, value: String, route: String) -> some View {
    Link(destination: WidgetConfig.routeURL(route)) {
      HStack(spacing: 5) {
        Image(systemName: icon)
          .font(.system(size: 9, weight: .bold))
          .foregroundColor(WidgetConfig.purpleMid)
          .frame(width: 12)
        Text(label)
          .font(.system(size: 10, weight: .medium, design: .rounded))
          .foregroundColor(WidgetConfig.inkSecondary)
          .lineLimit(1)
        Spacer(minLength: 0)
        Text(value)
          .font(.system(size: 11, weight: .bold, design: .rounded))
          .foregroundColor(WidgetConfig.inkPrimary)
      }
      .accessibilityLabel("\(label): \(value)")
    }
  }

  private func statLine(_ label: String, _ value: String) -> some View {
    HStack {
      Text(label)
        .font(.system(size: 9, weight: .medium, design: .rounded))
        .foregroundColor(WidgetConfig.inkSecondary)
      Spacer(minLength: 0)
      Text(value)
        .font(.system(size: 10.5, weight: .bold, design: .rounded))
        .foregroundColor(WidgetConfig.inkPrimary)
    }
  }

  private func metricTile(_ label: String, _ value: String) -> some View {
    VStack(spacing: 2) {
      Text(value)
        .font(.system(size: 13, weight: .bold, design: .rounded))
        .foregroundColor(WidgetConfig.inkPrimary)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
      Text(label)
        .font(.system(size: 7.5, weight: .semibold, design: .rounded))
        .foregroundColor(WidgetConfig.inkSecondary)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, 5)
    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.72)))
  }

  @ViewBuilder
  private func dailyGoalCompact(_ data: TodayData) -> some View {
    if data.hasGoal && data.goalTarget > 0 {
      Link(destination: WidgetConfig.routeURL("/statistics/goals")) {
        VStack(alignment: .leading, spacing: 2) {
          HStack {
            Text(data.goalLabel)
              .font(.system(size: 9, weight: .semibold, design: .rounded))
              .foregroundColor(WidgetConfig.inkSecondary)
              .lineLimit(1)
            Spacer(minLength: 0)
            Text(data.goalComplete
              ? "Complete"
              : "\(data.goalCurrent)/\(data.goalTarget) · \(data.goalRemaining) to go")
              .font(.system(size: 9, weight: .bold, design: .rounded))
              .foregroundColor(data.goalComplete ? WidgetConfig.purpleMid : WidgetConfig.inkPrimary)
              .lineLimit(1)
          }
          BooklynnProgressBar(value: Double(data.goalPercent) / 100.0, color: data.goalComplete ? WidgetConfig.purpleMid : WidgetConfig.peach)
        }
        .accessibilityLabel("\(data.goalLabel): \(data.goalCurrent) of \(data.goalTarget)")
      }
    } else {
      Link(destination: WidgetConfig.routeURL("/statistics/goals")) {
        Text("Set a daily goal")
          .font(.system(size: 9.5, weight: .semibold, design: .rounded))
          .foregroundColor(WidgetConfig.purpleMid)
      }
    }
  }

  @ViewBuilder
  private func weekActivityChart(_ data: TodayData, height: CGFloat, showLegend: Bool = false) -> some View {
    let maxMinutes = max(1, data.week.map { $0.readingMinutes + $0.listeningMinutes }.max() ?? 1)
    VStack(alignment: .leading, spacing: 2) {
      HStack(alignment: .bottom, spacing: 5) {
        ForEach(data.week) { point in
          VStack(spacing: 1) {
            VStack(spacing: 1) {
              if point.listeningMinutes > 0 {
                RoundedRectangle(cornerRadius: 2)
                  .fill(WidgetConfig.peach)
                  .frame(height: max(2, height * CGFloat(point.listeningMinutes) / CGFloat(maxMinutes)))
              }
              if point.readingMinutes > 0 {
                RoundedRectangle(cornerRadius: 2)
                  .fill(WidgetConfig.purpleMid)
                  .frame(height: max(2, height * CGFloat(point.readingMinutes) / CGFloat(maxMinutes)))
              }
              if point.readingMinutes == 0 && point.listeningMinutes == 0 {
                RoundedRectangle(cornerRadius: 2)
                  .fill(WidgetConfig.lilacTrack.opacity(0.6))
                  .frame(height: 2)
              }
            }
            if showLegend, let letter = weekdayLetter(for: point.date) {
              Text(letter)
                .font(.system(size: 7, weight: .semibold, design: .rounded))
                .foregroundColor(WidgetConfig.inkMuted)
            }
          }
          .frame(maxWidth: .infinity)
          .accessibilityLabel("\(point.date): \(point.readingMinutes) reading minutes, \(point.listeningMinutes) listening minutes")
        }
      }
      if showLegend {
        HStack(spacing: 8) {
          legendDot(color: WidgetConfig.purpleMid, label: "Reading")
          legendDot(color: WidgetConfig.peach, label: "Listening")
        }
      }
    }
  }

  private func legendDot(color: Color, label: String) -> some View {
    HStack(spacing: 3) {
      RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 8, height: 5)
      Text(label)
        .font(.system(size: 8, weight: .semibold, design: .rounded))
        .foregroundColor(WidgetConfig.inkSecondary)
    }
  }

  private func comparisonText(_ data: TodayData) -> String {
    let todayTotal = data.readingMinutes + data.listeningMinutes
    let yesterdayTotal = data.previousReadingMinutes + data.previousListeningMinutes
    let delta = todayTotal - yesterdayTotal
    if delta == 0 { return "Same active time as yesterday" }
    if delta > 0 { return "\(delta) min more than yesterday" }
    return "\(-delta) min less than yesterday"
  }

  // MARK: - 6. Reading Goals

  @ViewBuilder
  private var goalsView: some View {
    if !entry.signedIn {
      signedOutView(message: "Sign in to track your goals.")
    } else {
      let data = entry.goals
      let selected = selectedGoal(data)
      VStack(alignment: .leading, spacing: 8) {
        HStack(spacing: 5) {
          BooklynnSparklesView()
          Text(data.label)
            .font(.system(size: 12.5, weight: .bold, design: .rounded))
            .foregroundColor(WidgetConfig.inkPrimary)
            .lineLimit(1)
          Spacer(minLength: 0)
        }
        if data.needsGoal || selected == nil {
          VStack(spacing: 6) {
            Text("No reading goals yet.")
              .font(.system(size: 11.5, weight: .semibold, design: .rounded))
              .foregroundColor(WidgetConfig.inkSecondary)
            Link(destination: WidgetConfig.routeURL("/statistics/goals")) {
              ClayPurplePillStyle(title: "Set a Goal", fontSize: 11.5, height: 30)
            }
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if family == .systemSmall {
          goalRing(selected!, diameter: 76)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if family == .systemMedium {
          let list = Array(data.goals.prefix(3))
          VStack(spacing: 7) {
            if let selected, let first = list.first, first.id == selected.id {
              HStack(spacing: 10) {
                goalRing(selected, diameter: 54)
                goalText(selected)
                Spacer(minLength: 0)
              }
            }
            ForEach(list.filter { $0.id != selected?.id }.prefix(2)) { goal in
              goalProgressRow(goal)
            }
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
          VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
              goalRing(selected!, diameter: 62)
              goalText(selected!)
              Spacer(minLength: 0)
            }
            Text("All active goals")
              .font(.system(size: 9.5, weight: .bold, design: .rounded))
              .foregroundColor(WidgetConfig.inkMuted)
            ForEach(data.goals.prefix(5)) { goal in
              goalProgressRow(goal, detailed: true)
            }
            Spacer(minLength: 0)
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .contentShape(Rectangle())

    }
  }

  private func selectedGoal(_ data: GoalsData) -> GoalItem? {
    if let preferred = entry.preferredGoalId,
       preferred != "all",
       let match = data.goals.first(where: { $0.id == preferred }) {
      return match
    }
    return data.goals.first
  }

  private func goalRing(_ goal: GoalItem, diameter: CGFloat) -> some View {
    let progress = goal.target > 0 ? min(1, max(0, Double(goal.current) / Double(goal.target))) : 0
    return ZStack {
      Circle()
        .stroke(WidgetConfig.lilacTrack, lineWidth: 7)
      Circle()
        .trim(from: 0, to: CGFloat(progress))
        .stroke(
          goal.completed ? WidgetConfig.gold : WidgetConfig.purpleMid,
          style: StrokeStyle(lineWidth: 7, lineCap: .round)
        )
        .rotationEffect(.degrees(-90))
      VStack(spacing: 0) {
        Text("\(goal.percent)%")
          .font(.system(size: diameter * 0.22, weight: .bold, design: .rounded))
          .foregroundColor(WidgetConfig.inkPrimary)
        if goal.completed {
          Image(systemName: "checkmark.seal.fill")
            .font(.system(size: 9))
            .foregroundColor(WidgetConfig.gold)
        }
      }
    }
    .frame(width: diameter, height: diameter)
    .accessibilityLabel("\(goal.label): \(goal.percent) percent, \(goal.current) of \(goal.target) \(goal.unit)")
  }

  private func goalText(_ goal: GoalItem) -> some View {
    VStack(alignment: .leading, spacing: 1) {
      Text(goal.label)
        .font(.system(size: 11.5, weight: .bold, design: .rounded))
        .foregroundColor(WidgetConfig.inkPrimary)
        .lineLimit(1)
      Text(goal.target > 0
        ? "\(goal.current) / \(goal.target) \(goal.unit)"
        : "Not set")
        .font(.system(size: 10, weight: .semibold, design: .rounded))
        .foregroundColor(WidgetConfig.inkSecondary)
        .lineLimit(1)
      if goal.completed {
        Text("Goal complete")
          .font(.system(size: 8.5, weight: .bold, design: .rounded))
          .foregroundColor(WidgetConfig.purpleMid)
      } else if goal.expired {
        Text("Goal period ended")
          .font(.system(size: 8.5, weight: .semibold, design: .rounded))
          .foregroundColor(WidgetConfig.inkMuted)
      } else {
        Text("\(goal.remaining) \(goal.unit) left\(goal.daysRemaining > 0 ? " · \(goal.daysRemaining)d" : "")")
          .font(.system(size: 8.5, weight: .semibold, design: .rounded))
          .foregroundColor(WidgetConfig.inkMuted)
          .lineLimit(1)
      }
    }
  }

  private func goalProgressRow(_ goal: GoalItem, detailed: Bool = false) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      HStack {
        Text(goal.label)
          .font(.system(size: 9.5, weight: .semibold, design: .rounded))
          .foregroundColor(WidgetConfig.inkSecondary)
          .lineLimit(1)
        Spacer(minLength: 0)
        Text(goal.target > 0 ? "\(goal.current)/\(goal.target) \(goal.unit)" : "Not set")
          .font(.system(size: 9.5, weight: .bold, design: .rounded))
          .foregroundColor(WidgetConfig.inkPrimary)
          .lineLimit(1)
      }
      BooklynnProgressBar(
        value: goal.target > 0 ? Double(goal.percent) / 100.0 : 0,
        color: goal.completed ? WidgetConfig.gold : WidgetConfig.purpleMid
      )
      if detailed && !goal.completed && !goal.expired && goal.remaining > 0 {
        Text("\(goal.remaining) \(goal.unit) to go")
          .font(.system(size: 8, weight: .medium, design: .rounded))
          .foregroundColor(WidgetConfig.inkMuted)
      }
    }
    .accessibilityElement(children: .combine)
  }

  // MARK: - 7. Reading Calendar

  private var calendarMonthState: (year: Int, month: Int, selected: String?) {
    let cal = Calendar.current
    let now = Date()
    let d = WidgetConfig.defaults
    let year = d?.object(forKey: "calendar_year") != nil
      ? d?.integer(forKey: "calendar_year") ?? cal.component(.year, from: now)
      : cal.component(.year, from: now)
    let month = d?.object(forKey: "calendar_month") != nil
      ? d?.integer(forKey: "calendar_month") ?? cal.component(.month, from: now)
      : cal.component(.month, from: now)
    let selected = d?.string(forKey: "calendar_selected_date") ?? ""
    return (min(3000, max(1900, year)), min(12, max(1, month)), selected.isEmpty ? nil : selected)
  }

  private func monthInfo(year: Int, month: Int) -> (days: Int, leading: Int, title: String) {
    let cal = Calendar.current
    let first = cal.date(from: DateComponents(year: year, month: month, day: 1)) ?? Date()
    let days = cal.range(of: .day, in: .month, for: first)?.count ?? 30
    let weekday = cal.component(.weekday, from: first)
    let firstWeekday = max(1, cal.firstWeekday)
    let leading = (weekday - firstWeekday + 7) % 7
    let formatter = DateFormatter()
    formatter.locale = Locale.current
    formatter.dateFormat = "MMMM yyyy"
    return (days, leading, formatter.string(from: first))
  }

  private func calendarDay(_ key: String) -> CalendarDayInfo? {
    entry.calendar.history[key]
  }

  private func keyFor(year: Int, month: Int, day: Int) -> String {
    String(format: "%04d-%02d-%02d", year, month, day)
  }

  @ViewBuilder
  private var calendarView: some View {
    if !entry.signedIn {
      signedOutView(message: "Sign in to view your calendar.")
    } else {
      let state = calendarMonthState
      let info = monthInfo(year: state.year, month: state.month)
      let todayKey = dateKey(Date())
      let cal = Calendar.current
      Group {
        if family == .systemSmall {
          VStack(alignment: .leading, spacing: 6) {
            HStack {
              Text(info.title)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundColor(WidgetConfig.inkPrimary)
                .lineLimit(1)
              Spacer(minLength: 0)
            }
            weekCompactRow(year: state.year, month: state.month, todayKey: todayKey, cal: cal)
            Spacer(minLength: 0)
            let activeCount = activeDays(year: state.year, month: state.month, days: info.days)
            Text("\(activeCount) active days this month")
              .font(.system(size: 10, weight: .semibold, design: .rounded))
              .foregroundColor(WidgetConfig.inkSecondary)
            Text("Today: \(todayKey)")
              .font(.system(size: 9.5, weight: .medium, design: .rounded))
              .foregroundColor(WidgetConfig.inkMuted)
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else if family == .systemMedium {
          VStack(alignment: .leading, spacing: 6) {
            calendarHeader(year: state.year, month: state.month, title: info.title)
            weekdayHeader()
            calendarGrid(year: state.year, month: state.month, days: info.days, leading: info.leading, todayKey: todayKey, selected: state.selected, interactive: false, cellHeight: 18)
            HStack {
              Text("\(activeDays(year: state.year, month: state.month, days: info.days)) active days")
                .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                .foregroundColor(WidgetConfig.inkSecondary)
              Spacer()
              calendarLegend(compact: true)
            }
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
          VStack(alignment: .leading, spacing: 6) {
            calendarHeader(year: state.year, month: state.month, title: info.title, showToday: true)
            weekdayHeader()
            calendarGrid(year: state.year, month: state.month, days: info.days, leading: info.leading, todayKey: todayKey, selected: state.selected, interactive: true, cellHeight: 26)
            calendarLegend(compact: false)
            let selectedKey = state.selected ?? todayKey
            let summary = calendarDay(selectedKey)
            HStack(alignment: .top, spacing: 8) {
              VStack(alignment: .leading, spacing: 2) {
                Text("Selected: \(selectedKey)")
                  .font(.system(size: 10, weight: .bold, design: .rounded))
                  .foregroundColor(WidgetConfig.inkPrimary)
                if let summary {
                  Text("Pages \(summary.pagesRead) · Reading \(summary.readingMinutes)m · Listening \(summary.listeningMinutes)m")
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .foregroundColor(WidgetConfig.inkSecondary)
                    .lineLimit(2)
                  Text("Chapters heard \(summary.chaptersListened) · Books finished \(summary.booksCompleted)")
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .foregroundColor(WidgetConfig.inkSecondary)
                    .lineLimit(1)
                } else {
                  Text("No recorded activity for this date.")
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .foregroundColor(WidgetConfig.inkMuted)
                }
              }
              Spacer(minLength: 0)
              Link(destination: WidgetConfig.routeURL("/reading-activity/calendar?date=\(selectedKey)")) {
                ClayPurplePillStyle(title: "Open date", fontSize: 10, height: 28)
              }
            }
            Spacer(minLength: 0)
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
      }
    }
  }

  @ViewBuilder
  private func calendarHeader(year: Int, month: Int, title: String, showToday: Bool = false) -> some View {
    HStack(spacing: 6) {
      if #available(iOS 17.0, *) {
        Button(intent: BooklynnCalendarNavIntent(step: -1)) {
          ClayChipPillStyle(title: "‹", fontSize: 14, height: 24, width: 30)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Previous month")
      }
      Text(title)
        .font(.system(size: 12.5, weight: .bold, design: .rounded))
        .foregroundColor(WidgetConfig.inkPrimary)
        .lineLimit(1)
      if #available(iOS 17.0, *) {
        Button(intent: BooklynnCalendarNavIntent(step: 1)) {
          ClayChipPillStyle(title: "›", fontSize: 14, height: 24, width: 30)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Next month")
        if showToday {
          Button(intent: BooklynnCalendarNavIntent(step: 0, reset: true)) {
            ClayChipPillStyle(title: "Today", fontSize: 9, height: 24)
          }
          .buttonStyle(.plain)
          .accessibilityLabel("Back to current month")
        }
      }
      Spacer(minLength: 0)
    }
  }

  @ViewBuilder
  private func weekdayHeader() -> some View {
    let letters = weekdayInitials()
    HStack(spacing: 3) {
      ForEach(Array(letters.enumerated()), id: \.offset) { _, letter in
        Text(letter)
          .font(.system(size: 8, weight: .bold, design: .rounded))
          .foregroundColor(WidgetConfig.inkMuted)
          .frame(maxWidth: .infinity)
      }
    }
  }

  @ViewBuilder
  private func calendarGrid(
    year: Int,
    month: Int,
    days: Int,
    leading: Int,
    todayKey: String,
    selected: String?,
    interactive: Bool,
    cellHeight: CGFloat
  ) -> some View {
    let totalCells = ((leading + days + 6) / 7) * 7
    let columns = Array(repeating: GridItem(.flexible(), spacing: 3), count: 7)
    LazyVGrid(columns: columns, spacing: 3) {
      ForEach(0..<totalCells, id: \.self) { index in
        let dayNumber = index - leading + 1
        if dayNumber < 1 || dayNumber > days {
          Color.clear.frame(height: cellHeight)
        } else {
          let key = keyFor(year: year, month: month, day: dayNumber)
          let info = calendarDay(key)
          let isToday = key == todayKey
          let isSelected = key == selected
          let cell = calendarDayCell(
            day: dayNumber,
            info: info,
            isToday: isToday,
            isSelected: isSelected,
            height: cellHeight
          )
          if interactive {
            if #available(iOS 17.0, *) {
              Button(intent: BooklynnCalendarSelectIntent(date: key)) { cell }
                .buttonStyle(.plain)
                .accessibilityLabel(calendarAccessibility(key: key, day: dayNumber, info: info, isToday: isToday))
            } else {
              cell
            }
          } else {
            cell
          }
        }
      }
    }
  }

  private func calendarAccessibility(key: String, day: Int, info: CalendarDayInfo?, isToday: Bool) -> String {
    var parts = ["\(key)"]
    if let info {
      if info.reading { parts.append("reading") }
      if info.listening { parts.append("listening") }
      if info.bookCompleted { parts.append("book completed") }
      if !info.active && !info.bookCompleted { parts.append("no activity") }
    } else {
      parts.append("no activity")
    }
    if isToday { parts.append("today") }
    return parts.joined(separator: ", ")
  }

  @ViewBuilder
  private func calendarDayCell(day: Int, info: CalendarDayInfo?, isToday: Bool, isSelected: Bool, height: CGFloat) -> some View {
    let state = info?.state ?? "none"
    let completed = info?.bookCompleted ?? false
    ZStack {
      RoundedRectangle(cornerRadius: 6, style: .continuous)
        .fill(isSelected ? WidgetConfig.lavenderMid : Color.white.opacity(0.55))
      if isToday {
        RoundedRectangle(cornerRadius: 6, style: .continuous)
          .stroke(WidgetConfig.purpleMid, lineWidth: 1.4)
      }
      VStack(spacing: 1) {
        Text("\(day)")
          .font(.system(size: 8, weight: .bold, design: .rounded))
          .foregroundColor(WidgetConfig.inkPrimary)
        activityShape(state: state, completed: completed)
      }
    }
    .frame(height: height)
  }

  @ViewBuilder
  private func activityShape(state: String, completed: Bool) -> some View {
    ZStack {
      switch state {
      case "reading":
        Circle().fill(WidgetConfig.purpleMid).frame(width: 5, height: 5)
      case "listening":
        Circle().stroke(WidgetConfig.peach, lineWidth: 1.5).frame(width: 6, height: 6)
      case "both":
        RoundedRectangle(cornerRadius: 1.5)
          .fill(WidgetConfig.purpleMid)
          .frame(width: 6, height: 6)
          .overlay(RoundedRectangle(cornerRadius: 1.5).stroke(WidgetConfig.peach, lineWidth: 1.2))
      default:
        Circle().stroke(WidgetConfig.lilacTrack, lineWidth: 1).frame(width: 5, height: 5)
      }
      if completed {
        Image(systemName: "star.fill")
          .font(.system(size: 4))
          .foregroundColor(WidgetConfig.gold)
          .offset(x: 5, y: -5)
      }
    }
  }

  @ViewBuilder
  private func calendarLegend(compact: Bool) -> some View {
    if compact {
      HStack(spacing: 5) {
        Circle().fill(WidgetConfig.purpleMid).frame(width: 6, height: 6)
        Circle().stroke(WidgetConfig.peach, lineWidth: 1.5).frame(width: 6, height: 6)
        RoundedRectangle(cornerRadius: 1.5).fill(WidgetConfig.purpleMid).frame(width: 6, height: 6)
        Image(systemName: "star.fill").font(.system(size: 6)).foregroundColor(WidgetConfig.gold)
      }
      .accessibilityLabel("Legend: circle reading, ring listening, square both, star book finished")
    } else {
      HStack(spacing: 8) {
        legendItem(label: "Reading") { Circle().fill(WidgetConfig.purpleMid).frame(width: 7, height: 7) }
        legendItem(label: "Listening") { Circle().stroke(WidgetConfig.peach, lineWidth: 1.5).frame(width: 7, height: 7) }
        legendItem(label: "Both") {
          RoundedRectangle(cornerRadius: 1.5)
            .fill(WidgetConfig.purpleMid)
            .frame(width: 7, height: 7)
            .overlay(RoundedRectangle(cornerRadius: 1.5).stroke(WidgetConfig.peach, lineWidth: 1.2))
        }
        legendItem(label: "Finished") { Image(systemName: "star.fill").font(.system(size: 6)).foregroundColor(WidgetConfig.gold) }
      }
    }
  }

  private func legendItem<Symbol: View>(label: String, @ViewBuilder symbol: () -> Symbol) -> some View {
    HStack(spacing: 3) {
      symbol()
      Text(label)
        .font(.system(size: 8, weight: .semibold, design: .rounded))
        .foregroundColor(WidgetConfig.inkSecondary)
    }
    .accessibilityElement(children: .combine)
  }

  private func activeDays(year: Int, month: Int, days: Int) -> Int {
    var count = 0
    for day in 1...max(1, days) {
      let key = keyFor(year: year, month: month, day: day)
      if let info = calendarDay(key), info.active { count += 1 }
    }
    return count
  }

  @ViewBuilder
  private func weekCompactRow(year: Int, month: Int, todayKey: String, cal: Calendar) -> some View {
    let now = Date()
    let weekday = cal.component(.weekday, from: now)
    let firstWeekday = max(1, cal.firstWeekday)
    let offsetToStart = (weekday - firstWeekday + 7) % 7
    let start = cal.date(byAdding: .day, value: -offsetToStart, to: cal.startOfDay(for: now)) ?? now
    HStack(spacing: 3) {
      ForEach(0..<7, id: \.self) { index in
        let date = cal.date(byAdding: .day, value: index, to: start) ?? now
        let key = dateKey(date)
        let info = calendarDay(key)
        let letters = weekdayInitials()
        VStack(spacing: 2) {
          Text(letters[index])
            .font(.system(size: 7.5, weight: .bold, design: .rounded))
            .foregroundColor(WidgetConfig.inkMuted)
          ZStack {
            RoundedRectangle(cornerRadius: 5)
              .fill(key == todayKey ? WidgetConfig.lavenderMid : Color.white.opacity(0.6))
            activityShape(state: info?.state ?? "none", completed: info?.bookCompleted ?? false)
          }
          .frame(height: 20)
        }
        .frame(maxWidth: .infinity)
      }
    }
  }

  // MARK: - 8. Quick Voice Recorder / Transcripts

  @ViewBuilder
  private var transcriptView: some View {
    if !entry.signedIn {
      signedOutView(message: "Sign in to Booklynn to record voice notes.")
    } else {
      let voice = entry.voice
      VStack(alignment: .leading, spacing: 7) {
        HStack(spacing: 5) {
          BooklynnSparklesView()
          Text("Voice notes")
            .font(.system(size: 12.5, weight: .bold, design: .rounded))
            .foregroundColor(WidgetConfig.inkPrimary)
            .lineLimit(1)
          Spacer(minLength: 0)
        }
        Link(destination: WidgetConfig.routeURL("/voice-recorder?dictate=1")) {
          HStack(spacing: 5) {
            Image(systemName: "mic.fill")
              .font(.system(size: 11, weight: .bold))
            Text(family == .systemSmall ? "Record" : "Quick record")
              .font(.system(size: 12, weight: .bold, design: .rounded))
          }
          .foregroundColor(.white)
          .padding(.horizontal, 12)
          .frame(maxWidth: family == .systemSmall ? .infinity : nil)
          .frame(height: 32)
          .background(LinearGradient(colors: [WidgetConfig.purpleTop, WidgetConfig.purpleMid, WidgetConfig.purpleBottom], startPoint: .top, endPoint: .bottom))
          .clipShape(Capsule())
        }
        .accessibilityLabel("Quick record a voice note in Booklynn")

        if family == .systemSmall {
          ClayWell {
            VStack(alignment: .leading, spacing: 4) {
              if let latest = voice.recordings.first {
                Text(latest.title)
                  .font(.system(size: 10.5, weight: .bold, design: .rounded))
                  .foregroundColor(WidgetConfig.inkPrimary)
                  .lineLimit(1)
                Text(recordingMeta(latest))
                  .font(.system(size: 9, weight: .medium, design: .rounded))
                  .foregroundColor(WidgetConfig.inkSecondary)
                  .lineLimit(2)
                statusChip(latest, hidePreviews: voice.hidePreviews)
              } else if !voice.latestTranscript.isEmpty && !voice.hidePreviews {
                Text(voice.latestTranscript)
                  .font(.system(size: 9.5, weight: .regular, design: .rounded))
                  .foregroundColor(WidgetConfig.inkPrimary)
                  .lineLimit(4)
              } else {
                Text(voice.hidePreviews ? "Transcript previews hidden." : "No voice notes yet.")
                  .font(.system(size: 10, weight: .medium, design: .rounded))
                  .foregroundColor(WidgetConfig.inkMuted)
              }
              Spacer(minLength: 0)
            }
            .padding(8)
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if family == .systemMedium {
          let latest = voice.recordings.first
          ClayWell {
            VStack(alignment: .leading, spacing: 4) {
              if let latest {
                HStack {
                  Text(latest.title)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundColor(WidgetConfig.inkPrimary)
                    .lineLimit(1)
                  Spacer(minLength: 0)
                  statusChip(latest, hidePreviews: voice.hidePreviews)
                }
                Text(recordingMeta(latest))
                  .font(.system(size: 9, weight: .medium, design: .rounded))
                  .foregroundColor(WidgetConfig.inkSecondary)
                Text(previewText(latest, hidePreviews: voice.hidePreviews))
                  .font(.system(size: 10, weight: .regular, design: .rounded))
                  .foregroundColor(WidgetConfig.inkPrimary)
                  .lineLimit(3)
              } else if !voice.latestTranscript.isEmpty && !voice.hidePreviews {
                Text(voice.latestTranscript)
                  .font(.system(size: 10, weight: .regular, design: .rounded))
                  .foregroundColor(WidgetConfig.inkPrimary)
                  .lineLimit(4)
              } else {
                Text(voice.hidePreviews ? "Transcript previews hidden in widget settings." : "Tap Quick record to save your first voice note.")
                  .font(.system(size: 10.5, weight: .medium, design: .rounded))
                  .foregroundColor(WidgetConfig.inkMuted)
                  .multilineTextAlignment(.leading)
              }
              Spacer(minLength: 0)
            }
            .padding(10)
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
          ClayWell {
            VStack(alignment: .leading, spacing: 5) {
              if voice.recordings.isEmpty {
                Text(voice.hidePreviews ? "Transcript previews hidden." : "Tap Quick record to save your first voice note.")
                  .font(.system(size: 11, weight: .medium, design: .rounded))
                  .foregroundColor(WidgetConfig.inkMuted)
              } else {
                ForEach(voice.recordings.prefix(4)) { recording in
                  VStack(alignment: .leading, spacing: 1) {
                    HStack {
                      Text(recording.title)
                        .font(.system(size: 10.5, weight: .bold, design: .rounded))
                        .foregroundColor(WidgetConfig.inkPrimary)
                        .lineLimit(1)
                      Spacer(minLength: 0)
                      Text(recordingMeta(recording))
                        .font(.system(size: 8.5, weight: .medium, design: .rounded))
                        .foregroundColor(WidgetConfig.inkSecondary)
                        .lineLimit(1)
                      statusDot(recording)
                    }
                    Text(previewText(recording, hidePreviews: voice.hidePreviews))
                      .font(.system(size: 9.5, weight: .regular, design: .rounded))
                      .foregroundColor(WidgetConfig.inkSecondary)
                      .lineLimit(2)
                  }
                  .padding(.vertical, 2)
                }
              }
              Spacer(minLength: 0)
            }
            .padding(10)
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
  }

  private func recordingMeta(_ recording: VoiceRecording) -> String {
    var parts: [String] = []
    if recording.durationMs > 0 { parts.append(formatClock(recording.durationMs)) }
    if !recording.date.isEmpty {
      let formatter = ISO8601DateFormatter()
      if let date = formatter.date(from: recording.date) {
        let out = DateFormatter()
        out.dateStyle = .medium
        out.timeStyle = .short
        parts.append(out.string(from: date))
      } else {
        parts.append(String(recording.date.prefix(10)))
      }
    }
    return parts.joined(separator: " · ")
  }

  private func previewText(_ recording: VoiceRecording, hidePreviews: Bool) -> String {
    if hidePreviews { return "Transcript hidden" }
    if !recording.transcript.isEmpty { return recording.transcript }
    switch recording.status {
    case "pending": return "Transcribing…"
    case "failed": return "Transcription failed"
    default: return "No transcript"
    }
  }

  private func statusChip(_ recording: VoiceRecording, hidePreviews: Bool) -> some View {
    let label: String = {
      if hidePreviews { return "Hidden" }
      switch recording.status {
      case "ready": return "Ready"
      case "pending": return "Transcribing"
      case "failed": return "Failed"
      default: return "No text"
      }
    }()
    return Text(label)
      .font(.system(size: 8, weight: .bold, design: .rounded))
      .foregroundColor(WidgetConfig.inkSecondary)
      .padding(.horizontal, 5)
      .padding(.vertical, 1)
      .background(WidgetConfig.chipMid)
      .clipShape(Capsule())
  }

  @ViewBuilder
  private func statusDot(_ recording: VoiceRecording) -> some View {
    let color: Color = recording.status == "ready"
      ? WidgetConfig.purpleMid
      : (recording.status == "failed" ? WidgetConfig.peach : WidgetConfig.gold)
    Circle().fill(color).frame(width: 6, height: 6)
      .accessibilityLabel(recording.status)
  }

  // MARK: - 9. Personal Bookshelf

  @ViewBuilder
  private var bookshelfView: some View {
    if !entry.signedIn {
      signedOutView(message: "Sign in to Booklynn to see your bookshelf.")
    } else if let shelf = selectedShelf {
      VStack(alignment: .leading, spacing: 6) {
        HStack(spacing: 5) {
          BooklynnSparklesView()
          Text(shelf.name)
            .font(.system(size: 12.5, weight: .bold, design: .rounded))
            .foregroundColor(WidgetConfig.inkPrimary)
            .lineLimit(1)
          Spacer(minLength: 0)
          Text("\(shelf.bookCount)")
            .font(.system(size: 10, weight: .bold, design: .rounded))
            .foregroundColor(WidgetConfig.inkSecondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(WidgetConfig.chipMid)
            .clipShape(Capsule())
            .accessibilityLabel("\(shelf.bookCount) books")
        }
        ZStack {
          RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(LinearGradient(colors: [WidgetConfig.wellTop, WidgetConfig.wellBottom], startPoint: .top, endPoint: .bottom))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.white.opacity(0.9), lineWidth: 1))
          if shelf.empty {
            VStack(spacing: 4) {
              Image(systemName: "books.vertical")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(WidgetConfig.purpleMid)
              Text("This shelf is empty")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundColor(WidgetConfig.inkMuted)
              Link(destination: WidgetConfig.routeURL(shelf.route)) {
                ClayPurplePillStyle(title: "Open bookshelf", fontSize: 10.5, height: 26)
              }
            }
          } else if let url = BooklynnWidgetGroup.coverFileURL(relativePath: shelf.snapshot),
                    let image = UIImage(contentsOfFile: url.path) {
            Image(uiImage: image)
              .resizable()
              .scaledToFill()
              .frame(maxWidth: .infinity, maxHeight: .infinity)
              .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
              .accessibilityLabel("Snapshot of \(shelf.name) with \(shelf.bookCount) books")
          } else {
            VStack(spacing: 4) {
              Image(systemName: "books.vertical")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(WidgetConfig.purpleMid)
              Text("Open Booklynn to refresh this shelf")
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundColor(WidgetConfig.inkMuted)
                .multilineTextAlignment(.center)
            }
          }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        if family != .systemSmall {
          Link(destination: WidgetConfig.routeURL(shelf.route)) {
            ClayPurplePillStyle(title: "Open \(shelf.name)", fontSize: 11, height: 28)
              .frame(maxWidth: .infinity)
          }
          .accessibilityLabel("Open \(shelf.name) in Booklynn")
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    } else {
      VStack(spacing: 8) {
        headerTitle("Personal bookshelf")
        Text("No bookshelves yet.")
          .font(.system(size: 11.5, weight: .medium, design: .rounded))
          .foregroundColor(WidgetConfig.inkMuted)
        Link(destination: WidgetConfig.routeURL("/bookshelves")) {
          ClayPurplePillStyle(title: "Open bookshelves", fontSize: 11, height: 28)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
  }

  // MARK: - Shared Helpers

  private func headerTitle(_ text: String) -> some View {
    HStack(spacing: 5) {
      BooklynnSparklesView()
      Text(text)
        .font(.system(size: 12.5, weight: .bold, design: .rounded))
        .foregroundColor(WidgetConfig.inkPrimary)
        .lineLimit(1)
      Spacer(minLength: 0)
    }
  }

  @ViewBuilder
  private func audioControl(
    route: String,
    command: String,
    title: String,
    primary: Bool,
    fullWidth: Bool = false,
    width: CGFloat? = nil
  ) -> some View {
    let pill = Group {
      if primary {
        ClayPurplePillStyle(title: title, fontSize: 12, horizontalPadding: 12, height: 32)
      } else {
        ClayChipPillStyle(title: title, fontSize: 10.5, height: 32, width: width ?? 48)
      }
    }
    .frame(maxWidth: fullWidth ? .infinity : nil)
    if #available(iOS 17.0, *),
       route.hasPrefix("/audiobooks/") || route.hasPrefix("/listen/") {
      Button(intent: BooklynnAudioControlIntent(route: route, command: command)) {
        pill
      }
      .buttonStyle(.plain)
      .accessibilityLabel(title)
    } else {
      Link(destination: WidgetConfig.routeURL(route.isEmpty ? "/audiobooks" : route)) {
        pill
      }
      .accessibilityLabel(title)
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
        .font(.system(size: 11.5, weight: .medium, design: .rounded))
        .foregroundColor(WidgetConfig.inkMuted)
        .multilineTextAlignment(.center)
      Link(destination: WidgetConfig.routeURL("/home")) {
        ClayPurplePillStyle(title: "Sign in", fontSize: 12, horizontalPadding: 16, height: 30)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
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

struct ReadingCalendarWidget: Widget {
  var body: some WidgetConfiguration { makeBooklynnWidgetConfiguration(type: .calendar) }
}

struct ReadingGoalsLegacyWidget: Widget {
  var body: some WidgetConfiguration { makeBooklynnWidgetConfiguration(type: .goals) }
}

struct PersonalBookshelfLegacyWidget: Widget {
  var body: some WidgetConfiguration { makeBooklynnWidgetConfiguration(type: .bookshelf) }
}

#if canImport(AppIntents)
@available(iOS 17.0, *)
struct ReadingGoalsWidget: Widget {
  var body: some WidgetConfiguration {
    AppIntentConfiguration(
      kind: BooklynnWidgetType.goals.rawValue,
      intent: BooklynnGoalConfigurationIntent.self,
      provider: BooklynnGoalIntentProvider()
    ) { entry in
      BooklynnWidgetView(entry: entry, type: .goals)
    }
    .configurationDisplayName(BooklynnWidgetType.goals.name)
    .description(BooklynnWidgetType.goals.description)
    .supportedFamilies(BooklynnWidgetType.goals.families)
  }
}

@available(iOS 17.0, *)
struct PersonalBookshelfWidget: Widget {
  var body: some WidgetConfiguration {
    AppIntentConfiguration(
      kind: BooklynnWidgetType.bookshelf.rawValue,
      intent: BooklynnShelfConfigurationIntent.self,
      provider: BooklynnShelfIntentProvider()
    ) { entry in
      BooklynnWidgetView(entry: entry, type: .bookshelf)
    }
    .configurationDisplayName(BooklynnWidgetType.bookshelf.name)
    .description(BooklynnWidgetType.bookshelf.description)
    .supportedFamilies(BooklynnWidgetType.bookshelf.families)
  }
}
#endif

// MARK: - Temporary free-signing network diagnostic
private struct WidgetNetworkProbeEntry: TimelineEntry {
  let date: Date
  let status: String
  let groupAvailable: Bool
}

private struct WidgetNetworkProbeProvider: TimelineProvider {
  func placeholder(in context: Context) -> WidgetNetworkProbeEntry {
    WidgetNetworkProbeEntry(date: Date(), status: "Waiting for test", groupAvailable: false)
  }

  func getSnapshot(in context: Context, completion: @escaping (WidgetNetworkProbeEntry) -> Void) {
    completion(WidgetNetworkProbeEntry(date: Date(), status: "Add widget to test", groupAvailable: BooklynnWidgetGroup.containerURL != nil))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<WidgetNetworkProbeEntry>) -> Void) {
    let groupAvailable = BooklynnWidgetGroup.containerURL != nil
    let configuration = URLSessionConfiguration.ephemeral
    configuration.timeoutIntervalForRequest = 10
    configuration.timeoutIntervalForResource = 15
    configuration.httpShouldSetCookies = false
    let session = URLSession(configuration: configuration)
    // Public HTTPS endpoint; no account data or credentials are transmitted.
    let url = URL(string: "https://example.com/")!
    session.dataTask(with: url) { _, response, error in
      let status: String
      if let error = error as NSError? {
        status = "Network error: \(error.code)"
      } else if let response = response as? HTTPURLResponse {
        status = (200..<300).contains(response.statusCode) ? "HTTPS passed" : "HTTP \(response.statusCode)"
      } else {
        status = "No HTTP response"
      }
      let entry = WidgetNetworkProbeEntry(date: Date(), status: status, groupAvailable: groupAvailable)
      completion(Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(1800))))
      session.finishTasksAndInvalidate()
    }.resume()
  }
}

private struct WidgetNetworkProbe: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "BooklynnNetworkProbe", provider: WidgetNetworkProbeProvider()) { entry in
      VStack(alignment: .leading, spacing: 6) {
        Text("Widget diagnostic").font(.headline)
        Text(entry.status).font(.caption).bold()
        Text(entry.groupAvailable ? "App Group available" : "App Group unavailable").font(.caption2)
        Text(entry.date, style: .time).font(.caption2)
      }
      .padding(8)
      .containerBackground(.fill.tertiary, for: .widget)
    }
    .configurationDisplayName("Booklynn Network Test")
    .description("Temporary HTTPS and App Group diagnostic. No personal data.")
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}

// MARK: - All widgets (8 preserved identifiers + Personal Bookshelf)

@main
struct BooklynnWidgetsBundle: WidgetBundle {
  @WidgetBundleBuilder
  var body: some Widget {
    WidgetNetworkProbe()
    AudiobookNowPlayingWidget()
    AudiobookShelfWidget()
    ReaderWidget()
    ReadingStreakWidget()
    TranscriptWidget()
    TodayActivityWidget()
    ReadingCalendarWidget()
    // The WidgetBundleBuilder does not support runtime availability branches.
    // Register only the iOS 17+ intent widgets on supported deployments.
    #if canImport(AppIntents)
    ReadingGoalsWidget()
    PersonalBookshelfWidget()
    #else
    ReadingGoalsLegacyWidget()
    PersonalBookshelfLegacyWidget()
    #endif
  }
}

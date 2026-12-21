import Flutter
import UIKit
import UserNotifications

final class BooklynnNotificationsIos {
  static let shared = BooklynnNotificationsIos()

  private let categories: Set<String> = ["reading", "milestones", "reviews", "tbr", "reports", "updates"]
  private let defaultEnabled: Set<String> = ["reading", "milestones", "reviews", "reports"]
  private let reminderIdentifier = "booklynn_daily_reading_reminder"

  private var pendingRoute: String?

  private init() {}

  func register(with registry: FlutterPluginRegistry) {
    guard let registrar = registry.registrar(forPlugin: "BooklynnNotificationsIos") else {
      return
    }
    let channel = FlutterMethodChannel(
      name: "booklynn/notifications",
      binaryMessenger: registrar.messenger()
    )
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
  }

  func recordTappedNotification(userInfo: [AnyHashable: Any]) {
    if userInfo["booklynnLocal"] as? Bool == true && userInfo["owner"] as? String != currentOwner() { return }
    if let route = userInfo["actionRoute"] as? String, !route.isEmpty {
      pendingRoute = route
    }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any]
    switch call.method {
    case "requestPermission":
      let owner = currentOwner()
      guard owner != "guest", args?["owner"] as? String == owner else { result(false); return }
      UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { allowed, _ in
        DispatchQueue.main.async {
          if allowed && owner == self.currentOwner() { self.scheduleDailyReminder() }
          result(allowed && owner == self.currentOwner())
        }
      }
    case "state":
      getState(result: result)
    case "setOwner":
      let owner = (args?["owner"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
      setCurrentOwner((owner?.isEmpty == false) ? owner! : "guest")
      scheduleDailyReminder()
      result(nil)
    case "setSession":
      let owner = (args?["owner"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
      setCurrentOwner((owner?.isEmpty == false) ? owner! : "guest")
      scheduleDailyReminder()
      result(nil)
    case "clearSession":
      setCurrentOwner("guest")
      scheduleDailyReminder()
      result(nil)
    case "configure":
      guard let category = args?["category"] as? String,
            categories.contains(category),
            let enabled = args?["enabled"] as? Bool,
            let hour = (args?["hour"] as? NSNumber)?.intValue,
            let minute = (args?["minute"] as? NSNumber)?.intValue,
            (0...23).contains(hour), (0...59).contains(minute) else {
        result(FlutterError(code: "INVALID_NOTIFICATION", message: "Invalid notification settings.", details: nil))
        return
      }
      let owner = currentOwner()
      var prefs = loadPrefs(owner: owner)
      prefs[category] = enabled
      prefs["hour"] = hour
      prefs["minute"] = minute
      savePrefs(prefs, owner: owner)
      if category == "reading" {
        scheduleDailyReminder()
      }
      result(nil)
    case "configureAll":
      guard let hour = (args?["hour"] as? NSNumber)?.intValue,
            let minute = (args?["minute"] as? NSNumber)?.intValue,
            (0...23).contains(hour), (0...59).contains(minute) else {
        result(FlutterError(code: "INVALID_NOTIFICATION", message: "Invalid reminder time.", details: nil))
        return
      }
      let rawOwner = (args?["owner"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
      let owner = (rawOwner?.isEmpty == false) ? rawOwner! : currentOwner()
      guard owner == currentOwner() else { result(nil); return }
      let enabledList = (args?["enabled"] as? [String]) ?? []
      let enabledSet = Set(enabledList.map { $0.lowercased() })
      var prefs = loadPrefs(owner: owner)
      prefs["hour"] = hour
      prefs["minute"] = minute
      for cat in categories {
        prefs[cat] = enabledSet.contains(cat)
      }
      savePrefs(prefs, owner: owner)
      scheduleDailyReminder()
      result(nil)
    case "publish":
      guard let sender = args?["owner"] as? String, sender == currentOwner(), sender != "guest" else { result(nil); return }
      guard let id = args?["id"] as? String,
            let category = args?["category"] as? String,
            let title = args?["title"] as? String,
            let body = args?["body"] as? String else {
        result(FlutterError(code: "INVALID_NOTIFICATION", message: "Missing notification payload.", details: nil))
        return
      }
      let actionRoute = (args?["actionRoute"] as? String) ?? "/notifications"
      let bypass = (args?["bypassPreference"] as? Bool) ?? false
      publish(id: id, category: category, title: title, body: body, actionRoute: actionRoute, bypassPreference: bypass)
      result(nil)
    case "markRead":
      markRead(id: args?["id"] as? String)
      result(nil)
    case "takeRoute":
      let route = pendingRoute
      pendingRoute = nil
      result(route)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func getState(result: @escaping FlutterResult) {
    let owner = currentOwner()
    let prefs = loadPrefs(owner: owner)
    let hour = (prefs["hour"] as? Int) ?? 20
    let minute = (prefs["minute"] as? Int) ?? 0
    let enabled = categories.filter { isCategoryEnabled(prefs: prefs, category: $0) }.sorted()
    let historyJson = historyJsonString(owner: owner)

    UNUserNotificationCenter.current().getNotificationSettings { settings in
      let allowed: Bool
      switch settings.authorizationStatus {
      case .authorized, .provisional, .ephemeral:
        allowed = true
      default:
        allowed = false
      }
      DispatchQueue.main.async {
        result([
          "owner": owner,
          "hour": hour,
          "minute": minute,
          "enabled": enabled,
          "history": historyJson,
          "allowed": allowed,
        ])
      }
    }
  }

  private func scheduleDailyReminder() {
    let center = UNUserNotificationCenter.current()
    center.removePendingNotificationRequests(withIdentifiers: [reminderIdentifier])

    let owner = currentOwner()
    let prefs = loadPrefs(owner: owner)
    guard owner != "guest", isCategoryEnabled(prefs: prefs, category: "reading") else { return }

    let hour = (prefs["hour"] as? Int) ?? 20
    let minute = (prefs["minute"] as? Int) ?? 0

    let content = UNMutableNotificationContent()
    content.title = "Time to continue reading!"
    content.body = "Your current book is waiting for you in Booklynn."
    content.sound = .default
    content.userInfo = ["actionRoute": "/tracker/reading", "booklynnLocal": true, "owner": owner]

    var dateComponents = DateComponents()
    dateComponents.hour = hour
    dateComponents.minute = minute
    let trigger = UNCalendarNotificationTrigger(dateMatching: dateComponents, repeats: true)
    let request = UNNotificationRequest(identifier: reminderIdentifier, content: content, trigger: trigger)
    center.add(request, withCompletionHandler: nil)
  }

  private func publish(
    id: String,
    category: String,
    title: String,
    body: String,
    actionRoute: String,
    bypassPreference: Bool
  ) {
    let owner = currentOwner()
    let prefs = loadPrefs(owner: owner)
    if !bypassPreference && !isCategoryEnabled(prefs: prefs, category: category) {
      return
    }

    var history = loadHistory(owner: owner)
    if history.contains(where: { ($0["id"] as? String) == id }) { return }
    do {
      let item: [String: Any] = [
        "id": id,
        "category": category,
        "title": title,
        "body": body,
        "actionRoute": actionRoute,
        "read": false,
        "createdAtMs": Int64(Date().timeIntervalSince1970 * 1000.0),
      ]
      history.insert(item, at: 0)
      if history.count > 100 {
        history = Array(history.prefix(100))
      }
      saveHistory(history, owner: owner)
    }

    let content = UNMutableNotificationContent()
    content.title = title
    content.body = body
    content.sound = .default
    content.userInfo = ["actionRoute": actionRoute, "booklynnLocal": true, "owner": owner]

    let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 0.2, repeats: false)
    let request = UNNotificationRequest(identifier: "booklynn-\(id)", content: content, trigger: trigger)
    UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
  }

  private func markRead(id: String?) {
    let owner = currentOwner()
    var history = loadHistory(owner: owner)
    for index in history.indices {
      if id == nil || (history[index]["id"] as? String) == id {
        history[index]["read"] = true
      }
    }
    saveHistory(history, owner: owner)
  }

  private func currentOwner() -> String {
    let saved = UserDefaults.standard.string(forKey: "booklynn_notif_owner")?
      .trimmingCharacters(in: .whitespacesAndNewlines)
    return (saved?.isEmpty == false) ? saved! : "guest"
  }

  private func setCurrentOwner(_ owner: String) {
    if owner != currentOwner() {
      pendingRoute = nil
      let center = UNUserNotificationCenter.current()
      let ids = loadHistory(owner: currentOwner()).compactMap { item in
        (item["id"] as? String).map { "booklynn-" + $0 }
      } + [reminderIdentifier]
      center.removePendingNotificationRequests(withIdentifiers: ids)
      center.removeDeliveredNotifications(withIdentifiers: ids)
    }
    UserDefaults.standard.set(owner, forKey: "booklynn_notif_owner")
  }

  private func prefsKey(owner: String) -> String { "booklynn_notif_prefs_\(owner)" }
  private func historyKey(owner: String) -> String { "booklynn_notif_history_\(owner)" }

  private func loadPrefs(owner: String) -> [String: Any] {
    UserDefaults.standard.dictionary(forKey: prefsKey(owner: owner)) ?? [:]
  }

  private func savePrefs(_ prefs: [String: Any], owner: String) {
    UserDefaults.standard.set(prefs, forKey: prefsKey(owner: owner))
  }

  private func isCategoryEnabled(prefs: [String: Any], category: String) -> Bool {
    (prefs[category] as? Bool) ?? defaultEnabled.contains(category)
  }

  private func loadHistory(owner: String) -> [[String: Any]] {
    guard let data = UserDefaults.standard.data(forKey: historyKey(owner: owner)),
          let decoded = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
      return []
    }
    return decoded
  }

  private func saveHistory(_ history: [[String: Any]], owner: String) {
    if let data = try? JSONSerialization.data(withJSONObject: history) {
      UserDefaults.standard.set(data, forKey: historyKey(owner: owner))
    }
  }

  private func historyJsonString(owner: String) -> String {
    let history = loadHistory(owner: owner)
    guard let data = try? JSONSerialization.data(withJSONObject: history),
          let str = String(data: data, encoding: .utf8) else {
      return "[]"
    }
    return str
  }
}

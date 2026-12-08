import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    if let launchURL = launchOptions?[.url] as? URL {
      if launchURL.isFileURL {
        BooklynnIosBridge.shared.enqueueExternalURL(launchURL)
      } else {
        BooklynnIosBridge.shared.enqueueWidgetURL(launchURL)
      }
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  override func application(
    _ app: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    if url.isFileURL && BooklynnIosBridge.shared.enqueueExternalURL(url) {
      return true
    }
    if BooklynnIosBridge.shared.enqueueWidgetURL(url) {
      return true
    }
    return super.application(app, open: url, options: options)
  }

  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    if #available(iOS 14.0, *) {
      completionHandler([.banner, .list, .sound])
    } else {
      completionHandler([.alert, .sound])
    }
  }

  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    BooklynnNotificationsIos.shared.recordTappedNotification(
      userInfo: response.notification.request.content.userInfo
    )
    super.userNotificationCenter(center, didReceive: response, withCompletionHandler: completionHandler)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    BooklynnIosBridge.shared.register(with: engineBridge.pluginRegistry)
    BooklynnNotificationsIos.shared.register(with: engineBridge.pluginRegistry)
    BooklynnVoiceRecorderIos.shared.register(with: engineBridge.pluginRegistry)
    BooklynnVoiceoverIos.shared.register(with: engineBridge.pluginRegistry)
  }
}

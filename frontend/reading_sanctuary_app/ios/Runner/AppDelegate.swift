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
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "BooklynnJournalShare") {
      let channel = FlutterMethodChannel(name: "booklynn/journal_share", binaryMessenger: registrar.messenger())
      channel.setMethodCallHandler { call, result in
        guard call.method == "share", let args = call.arguments as? [String: Any],
              let data = args["bytes"] as? FlutterStandardTypedData,
              let name = args["name"] as? String else { result(FlutterMethodNotImplemented); return }
        DispatchQueue.main.async {
          let safeName = URL(fileURLWithPath: name).lastPathComponent
          guard !safeName.isEmpty, safeName != ".", safeName != "..", ["png", "pdf"].contains(URL(fileURLWithPath: safeName).pathExtension.lowercased()) else {
            result(FlutterError(code: "invalid_file", message: "Invalid export filename", details: nil)); return
          }
          let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
          do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent(safeName)
            try data.data.write(to: url, options: .atomic)
            guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState == .foregroundActive }),
                  var presenter = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController else {
              try? FileManager.default.removeItem(at: folder)
              result(FlutterError(code: "no_window", message: "Share window unavailable", details: nil)); return
            }
            while let next = presenter.presentedViewController { presenter = next }
            let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
            sheet.popoverPresentationController?.sourceView = presenter.view
            sheet.popoverPresentationController?.sourceRect = CGRect(x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 1, height: 1)
            sheet.completionWithItemsHandler = { _, completed, _, error in
              try? FileManager.default.removeItem(at: folder)
              if let error = error { result(FlutterError(code: "share_failed", message: error.localizedDescription, details: nil)) } else { result(completed) }
            }
            presenter.present(sheet, animated: true)
          } catch {
            try? FileManager.default.removeItem(at: folder)
            result(FlutterError(code: "share_failed", message: error.localizedDescription, details: nil))
          }
        }
      }
    }
    BooklynnIosBridge.shared.register(with: engineBridge.pluginRegistry)
    BooklynnNotificationsIos.shared.register(with: engineBridge.pluginRegistry)
    BooklynnVoiceRecorderIos.shared.register(with: engineBridge.pluginRegistry)
    BooklynnVoiceoverIos.shared.register(with: engineBridge.pluginRegistry)
  }
}

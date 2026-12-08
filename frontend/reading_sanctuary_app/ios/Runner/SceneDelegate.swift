import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    for context in connectionOptions.urlContexts {
      if context.url.isFileURL {
        BooklynnIosBridge.shared.enqueueExternalURL(context.url)
      } else {
        BooklynnIosBridge.shared.enqueueWidgetURL(context.url)
      }
    }
    super.scene(scene, willConnectTo: session, options: connectionOptions)
  }

  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    var unhandled = Set<UIOpenURLContext>()
    for context in URLContexts {
      if context.url.isFileURL && BooklynnIosBridge.shared.enqueueExternalURL(context.url) {
        continue
      }
      if BooklynnIosBridge.shared.enqueueWidgetURL(context.url) {
        continue
      }
      unhandled.insert(context)
    }
    if !unhandled.isEmpty {
      super.scene(scene, openURLContexts: unhandled)
    }
  }
}

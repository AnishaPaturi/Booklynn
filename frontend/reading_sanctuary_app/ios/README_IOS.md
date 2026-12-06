# Booklynn iOS Setup & Build Guide

Booklynn's Flutter source (`frontend/reading_sanctuary_app`) is adapted for iOS 15.0+ with native Swift bridges in `ios/Runner/`:

- `BooklynnIosBridge.swift`: Keep screen awake, reader screen brightness, AirDrop/Files sharing (`UIActivityViewController`), Apple Dictionary lookup (`UIReferenceLibraryViewController`), system fonts (`UIFont`), camera/photo OCR (`Vision`), language detection (`NaturalLanguage`), spoken question dictation (`SFSpeechRecognizer`), audio metadata (`AVURLAsset`), lock-screen TTS controls (`MPNowPlayingInfoCenter`), and incoming Files/AirDrop document handling.
- `BooklynnNotificationsIos.swift`: Daily reading reminders and local notification center via `UNUserNotificationCenter`.
- `BooklynnVoiceRecorderIos.swift`: 16 kHz mono WAV recording + live transcription via `AVAudioEngine` & `SFSpeechRecognizer`.
- `BooklynnVoiceoverIos.swift`: Offline device voiceover WAV synthesis via `AVSpeechSynthesizer.write`.

## Building on macOS / Xcode

1. Open `ios/Runner.xcworkspace` (or `ios/Runner.xcodeproj`) in Xcode on macOS.
2. Under **Runner -> Signing & Capabilities**, select your Apple Developer **Team** for bundle ID `com.booklynn.app` (or change `PRODUCT_BUNDLE_IDENTIFIER` to match your Apple Developer account).
3. Run:
   ```bash
   cd frontend/reading_sanctuary_app
   flutter pub get
   flutter build ipa
   ```
   Or trigger the **iOS Build** GitHub Actions workflow (`.github/workflows/ios-build.yml`) to verify compilation on `macos-latest`.

## Optional: Google Sign-In & Firebase Push Notifications on iOS

- **Google Sign-In**:
  1. Create an **iOS OAuth Client ID** in Google Cloud Console for bundle ID `com.booklynn.app`.
  2. Add `GOOGLE_IOS_CLIENT_ID=<your-ios-client-id>` to `frontend/reading_sanctuary_app/.env`.
  3. Add your reversed client ID (`com.googleusercontent.apps.<client-id-prefix>`) under `CFBundleURLSchemes` in `ios/Runner/Info.plist`.
- **Firebase / APNs Push Notifications**:
  1. Download `GoogleService-Info.plist` from Firebase Console for `com.booklynn.app` and place it at `ios/Runner/GoogleService-Info.plist` (and add it to the Xcode `Runner` target).
  2. In Xcode **Signing & Capabilities**, add **Push Notifications** and upload your APNs Key (`.p8`) in Firebase Console.

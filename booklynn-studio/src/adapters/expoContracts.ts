/**
 * Native Expo / React Native Adapter Contracts
 *
 * Keeps all platform-specific integrations behind clean interfaces so Booklynn's
 * core TypeScript engines, API contracts, data models, and 20 AI modules migrate
 * directly to Expo Router + Android APK + iOS (with WidgetKit / xtool evaluation).
 */

export interface NativeCapabilitiesMatrix {
  platform: "PWA Web" | "Android Native (Expo)" | "iOS Native (Expo)";
  liveSpeechStreaming: string;
  folderScanning: string;
  backgroundAudioAndLockScreen: string;
  homeScreenWidgets: string;
  shareTarget: string;
}

export const PLATFORM_ADAPTER_MATRIX: NativeCapabilitiesMatrix[] = [
  {
    platform: "PWA Web",
    liveSpeechStreaming: "Web Speech API (SpeechRecognition / webkitSpeechRecognition) + MediaRecorder + AnalyserNode",
    folderScanning: "File System Access API (showDirectoryPicker) + webkitdirectory input fallback",
    backgroundAudioAndLockScreen: "HTML5 Audio + Media Session API (active tab/PWA background)",
    homeScreenWidgets: "In-app Bookshelf Widget Studio snapshot preview only (PWA cannot install OS home widgets)",
    shareTarget: "Web Manifest share_target GET query routing",
  },
  {
    platform: "Android Native (Expo)",
    liveSpeechStreaming: "expo-speech-recognition / Android SpeechRecognizer + AudioRecord",
    folderScanning: "Android Storage Access Framework (SAF) persisted URI tree permissions",
    backgroundAudioAndLockScreen: "expo-audio / react-native-track-player + MediaSession foreground service",
    homeScreenWidgets: "Jetpack Glance / Android AppWidgetProvider consuming cached shelf PNG snapshots",
    shareTarget: "Android Intent Filters (SEND / SEND_MULTIPLE) via Expo config plugin",
  },
  {
    platform: "iOS Native (Expo)",
    liveSpeechStreaming: "SFSpeechRecognizer + AVAudioEngine (Info.plist NSSpeechRecognitionUsageDescription)",
    folderScanning: "UIDocumentPickerViewController security-scoped bookmarks",
    backgroundAudioAndLockScreen: "AVAudioSession playback category + MPRemoteCommandCenter",
    homeScreenWidgets: "SwiftUI WidgetKit extension + App Groups shared container (requires Apple signing; xtool under evaluation)",
    shareTarget: "iOS Share Extension + App Group handoff",
  },
];

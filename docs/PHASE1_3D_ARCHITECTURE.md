# Booklynn Phase 1: 3D Entry & Authentication Architecture

## 1. Engine Selection & Evaluation

We evaluated four mobile-compatible real-time 3D rendering options against Booklynn's pinned Flutter SDK (`3.47.6`, Dart `3.13.5`, Android, iOS, and headless Windows/Linux CI test runners):

| Candidate | Rendering Capabilities | Build & Test Compatibility Result | Verdict |
|---|---|---|---|
| **Google Filament (`thermion_flutter 0.8.0`)** | Native C++ PBR via Metal/Vulkan | Uses Dart native-assets `hook/build.dart` (`native_toolchain_c`), which attempts host C++ compilation on `flutter test` and fails on hosts without MSVC C++ Build Tools; large per-ABI native binaries. | Rejected |
| **Dart Three.js (`three_js` + `flutter_angle 0.3.9/0.4.2`)** | WebGL/ANGLE wrapper in Dart | Hardcodes `cmake_minimum_required(VERSION 3.31.4)` (blocking standard `cmake 3.22` Android SDK setups) and lacks `x86_64` JNI binaries for standard Android emulators. | Rejected |
| **Flutter GPU / `flutter_scene`** | Experimental Flutter Impeller GPU API | Requires `master`/main experimental channel flags incompatible with pinned `stable` `3.47.6`. | Rejected |
| **Three.js `r159` + `flutter_inappwebview ^6.2.0-beta.3`** | Genuine WebGL2 real-time GPU PBR (`MeshStandardMaterial`, `PCFSoftShadowMap`, `ACESFilmicToneMapping`, `DirectionalLight`, `PointLight`, `HemisphereLight`, `CanvasTexture`, `Raycaster`, deformable meshes) | Reuses existing `flutter_inappwebview` plugin (`flutter_epub_viewer`), adds <700 KB JS bundle (`assets/3d/three.min.js`), supports Android (`arm64-v8a` + `x86_64`), iOS (`WKWebView` Metal WebGL2), and Web, and degrades cleanly during headless `flutter test`. | **Selected** |

## 2. Shared 3D Rendering Infrastructure (`lib/core/rendering3d/`)

All three 3D screens reuse a single viewport, JS engine runtime (`assets/3d/sanctuary.html` + `assets/3d/sanctuary_engine.js`), and Dart abstraction layer rather than duplicating engine code per screen:

- `SanctuaryViewport` (`sanctuary_viewport.dart`): Hosts the active 3D surface (`ThreeJsWebViewBackend` / `InAppWebView`), manages `WidgetsBindingObserver` pause/resume on app backgrounding, pauses inactive viewports, forwards pan gestures and raycast normalized tap coordinates, triggers timeout/error fallback to `fallbackBuilder`, and releases GPU/Dart resources in `dispose()`.
- `Sanctuary3DBackend` & `ThreeJsWebViewBackend` (`sanctuary_backend.dart`): Bridges Dart scene commands (`loadScene`, `setStep`, `sendDrag`, `pickNormalized`, `pause`, `resume`, `dispose`) to `window.Booklynn3D` and receives `'booted'`, `'ready'`, and `'pick'` events via `booklynn3d` JS handlers.
- `SanctuaryCameraRig` (`camera_rig.dart`): Perspective camera keyframes (`CameraKeyframe`), smooth exponential damping transitions, focal-length-to-FOV projection, and clamped touch-drag orbit offsets.
- `SanctuaryLightingRig` (`lighting_rig.dart`): Coordinated light/dark sanctuary lighting presets (`HemisphereLight`, shadow-casting `DirectionalLight`, and warm `PointLight`).
- `SanctuaryMaterialLibrary` (`material_library.dart`) & `SanctuaryTextureFactory` (`texture_factory.dart`): Token-driven PBR material caching (`Booklynn3DMaterials`) paired with deterministic procedural linen cover, page block, printed sheet, and wood-grain textures (`CanvasTexture` in Three.js, RGBA descriptor cache in Dart).
- `SanctuaryGeometryFactory` (`geometry_factory.dart`): Pure-Dart procedural mesh generators (`ProceduralMeshData` for `box`, `curvedSpine`, `archedPageSheet`, `cylinder`, `sphere`, `cone`, `plane`).
- `RenderQualityConfig` (`quality_config.dart`): Adaptive presets (`high`, `balanced`, `powerSaver`) honoring `MediaQuery.disableAnimations` / `accessibleNavigation`.
- `SanctuaryAssetRegistry` (`asset_registry.dart`): Central resource tracking and idempotent disposal on screen exit.

## 3. Design System (`lib/core/design/booklynn_tokens.dart` & `lib/app/theme/app_theme.dart`)

- `BooklynnPalette` with full `BooklynnLightPalette` and `BooklynnDarkPalette` token sets.
- `AppTheme.parchment()` (light) and `AppTheme.dark()` (sanctuary evening dark mode) using shared palette tokens, `BooklynnSpacing`, `BooklynnDurations`, `BooklynnTypography`, and `Booklynn3DMaterials`.

## 4. Entry & Authentication Flow (`lib/app/router.dart`)

GoRouter enforces distinct responsibilities with redirect preservation and no redirect loops:

- `/` -> `SplashScreen`: Full 3D animated Booklynn cover + opening page while `AuthNotifier.restoreSession()` runs asynchronously; supports deep-link preservation, expired-session detection, slow-load feedback, and recoverable error state.
- `/landing` -> `LandingScreen`: Full 3D virtual reading sanctuary (bookshelf, physical books, reading desk, brass lamp, open showcase volume, raycast object inspection) with `"Your books. Your world. Your reading sanctuary."` and `Get Started -> /onboarding`, `Log In -> /login`, `Sign Up -> /signup`.
- `/onboarding` -> `OnboardingScreen`: Single shared `SanctuaryViewport` smoothly flying the camera across 5 progressive scenes (`Personal library`, `Reading experience`, `Listen to your books`, `Watch your journey grow`, `Enter your reading sanctuary`), with Swipe/Next/Previous/Skip controls and `OnboardingPreferences` completion persistence.
- `/login` -> `LoginScreen`: Native Flutter UI (no continuous 3D loop), inline error & session-expired banners, duplicate-submission lock, Forgot Password dialog, Google SSO, and protected-route redirect restoration.
- `/signup` -> `SignUpScreen`: Restored native Flutter registration screen matching `LoginScreen` and matching backend `/api/v1/users/register` contract (`email`, `password` 8–72 chars, optional `displayName` <=100 chars, optional `gender`), with duplicate-submission lock and automatic login handoff.

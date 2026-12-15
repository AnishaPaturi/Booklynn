# Phase C implementation checkpoint

Feature branch `feat/booklynn-phase-c` at 9da4ba6 follows Phase B 4e32949. No main update, production deployment, cloud storage provisioning or store submission. Phase C remains incomplete.

## Evidence

Local QA artifacts outside Git include [studio](qa-studio.png), [reloaded model](qa-reloaded.png), [widget with six books](qa-widget.png) and [Chrome recording](dist-native/studio.mp4). The 20.625 second capture uses eight recorded frames per second, so playback timing differs from wall time. The test used manual modeling. No AI result was generated.

|Scope|Status|Evidence and limitations|
|---|---|---|
|C1–2 overview and creation|Partially implemented|Existing authenticated shelf list, create, book membership, Home widget and individual selection. Limited construction choices, fixed three boards and three finish controls. No full custom construction wizard.|
|C3 individual shelf|Partially implemented|Pan, zoom, select books, manual earlier/later, alphabetical, shuffle, original order and rainbow by six generated binding colors. Interpolation honors reduced motion. First 19 books rendered on one row. No authentic spine integration into Room, collision solver, mixed orientations or multi-page shelf. Personal artwork remains available in book details.|
|C4 decoration and character studio|Partially implemented|Existing sanctuary decor, original procedural rig, configurable shelf position and one editable figure per scene. No catalogue of licensed literary models, discovery, acquisition, scan-to-character, GLB import, full decoration editor or physical contact solver. Existing ISBN lookup is book-only.|
|C5–8 reading collections|Partially implemented|Counts and shortcuts to filtered library views for active, planned, completed and DNF books. Uses existing status, history, progress and review flows. Dedicated immersive collection scenes and extended workflows remain open.|
|C9 freezing|Partially implemented|A real-time translucent ice shell and crystals grow on the interactive book in DNF editing. Reduced motion skips animation. No full reference-matched sequence, sound, thaw or cinematic acceptance test.|
|Manual figurine workflow|Implemented and verified on Chrome|Preview, seated feet below board, undo/redo, final confirmation, revision history and reload. Five geometry poses tested. Device verification outstanding.|
|Conversational editing|Dependency-blocked for live AI|Backend adapter and UI implemented for supported edits. No approved endpoint or credentials in this environment. Unavailable-provider behavior tested. Text, reference-photo recognition, identity preservation under live edits and regeneration remain unverified.|
|Widgets|Partially implemented|Approved scene rendered into an in-app snapshot on Chrome. Native capture awaits device verification.|
|Native Android and iOS extensions|Assigned to Phase H|No OS widget installed. Native integration, size-specific compositions, deep linking, private shared cache, refresh and lock-screen behavior remain mandatory.|
|Optional valuation, persistent generation queue and offline draft storage|Not implemented|No cost or value estimates shown.|
|Android|Implemented but awaiting device verification|ARM64 debug build and signature verified.|
|iOS|Partially implemented|Expo export only. No signed IPA or device test. xtool left for future evaluation.|
|PWA|Implemented and verified locally|Chrome installability and shell cache checked, API excluded. No device installation test.|

## Editing contract and decisions

From Shelves select Home widget or a named shelf, choose Customize shelf and Place figurine. Inspect with drag or pinch and change pose, hair, skin, eyes, expression, clothes, accessory, material, pattern, proportions, individual arms and legs, handheld book or flower, row, horizontal position, size and yaw. The middle and bottom boards support standing, sitting, leaning, reclining and edge poses. Edge yaw is visually limited to 32 degrees either way. Extreme combinations can intersect. The book prop is decorative. Arbitrary object interactions and photorealistic reconstruction are unsupported. The rig shares meshes and renders the stored parameters in Three.js. Theme colors follow Phase A. Buttons provide alternatives to gesture editing.

No prior provider-backed generator was found in the Expo or Spring implementation. I chose a constrained, synchronous chat-completions adapter. Configure only an approved HTTPS chat-completions endpoint with JSON output and vision support through backend environment variables FIGURE_CHAT_URL, FIGURE_CHAT_MODEL and FIGURE_CHAT_KEY. Do not put credentials in Expo. Restart the local API after configuration. No paid call was made. Test the unconfigured path before enabling this integration.

The current figure and eight recent edit labels provide context. A JPEG or PNG under 2 MB can be explicitly sent with a prompt when configured. Requests go through Spring. No application photo archive is created. Verify provider retention, billing and image processing permissions before use. Photo cropping and subject selection are outstanding. The provider must return a supported field patch or a limitation. Schema checks reject unknown fields and invalid values. Fields absent from the patch remain unchanged. The adapter cannot guarantee a provider understood intent. Review changed fields and geometry before confirmation. Regeneration reuses the preceding input. No external mesh generation or automatic asset licensing is assumed. In-memory throttling permits one attempt per account per minute per server. Distributed quotas, durable job states, cancellation, idempotency and billing records are outstanding.

## Persistence and Phase H handoff

V40 creates shelf_scene in the existing PostgreSQL datasource, applied only to local test PostgreSQL. GET and POST /api/v1/studio/{shelf} scope home or an owned shelf UUID to the authenticated account. POST /api/v1/studio/{shelf}/edit requests an unsaved preview. Approval locks the user row and checks the revision. Each shelf retains 25 approved versions of schema 1 with wood, name, visibility, ordered IDs up to 2,000 and figure parameters. No mesh binaries or chat stored. Deleted shelf records need cleanup policy. Existing Railway and Neon production infrastructure unchanged. Multiple-database routing remains unverified.

Home reloads the approved home scene on entry and periodically. Named shelves load on selection or explicit reload. Two tokens read the same revision and stale writes failed. No physical-device pair was tested. The studio retains 80 steps in memory. Switching screens or shelves discards unsaved work. No offline sync queue. The approved widget preview renders current owned books with the saved order and figure, independently of pending edits. Phase H should key snapshots by account, shelf, revision, membership, theme and size, refresh after changes, clear on logout and route authenticated taps to that shelf. The current preview produces one local composition only.

## Reproduction and results

Use the isolated local PostgreSQL and Spring setup in PHASE_A.md from the repository root. Run Maven with Java 25 in backend/reading-sanctuary-api. Use a fresh local JWT secret and port 51482. Spring compile and V40 succeeded. Start the PWA from frontend/booklynn in PowerShell.

```powershell
npm.cmd ci
npm.cmd run pwa
npm.cmd run serve
```

Visit http://localhost:51481 and use a disposable local account. From another terminal in frontend/booklynn with both servers running and AI unconfigured, run the following checks.

```powershell
npm.cmd run check
npx.cmd eslint src app plugins --max-warnings 0
npm.cmd test
npm.cmd run integration
npm.cmd run library
node --experimental-strip-types tests/studio.mjs
node --experimental-strip-types tests/studio-browser.mjs
npm.cmd run library-browser
node tests/install.mjs
```

TypeScript, lint, 11 unit tests, setup and library API regressions, studio geometry, authorization, invalid limits, stale revisions, cross-session reads, unavailable-provider handling, Chrome studio flow, library browser regression and installability passed. Set RECORD_STUDIO=1 with ffmpeg on PATH for recording. Chrome ran with software WebGL. The initial edge clearance test failed and passed after extending the lower legs. No sustained frame-rate, GPU memory, physical-device, full Maven or cloud load testing. Existing dependency audit findings in PHASE_B.md remain open.

```powershell
npx.cmd expo export --platform ios --output-dir dist-native/ios-c --max-workers 1
$env:JAVA_HOME="$HOME/.gradle/jdks/eclipse_adoptium-17-amd64-windows.2"
$env:ANDROID_HOME="$HOME/AppData/Local/Android/Sdk"
$env:BOOKLYNN_BUNDLE_DEBUG='1'
npx.cmd expo prebuild --platform android --no-install
$env:NODE_ENV='production'
Set-Location android
.\gradlew.bat :app:assembleDebug '-PreactNativeArchitectures=arm64-v8a' --max-workers=2
adb reverse tcp:51482 tcp:51482
adb install -r app/build/outputs/apk/debug/app-debug.apk
```

Local Android build took 66 seconds using the existing prebuild. [Saved APK](dist-native/Booklynn-Phase-C.apk) is debug signed, 75,349,991 bytes with embedded JavaScript. SHA256 88362742C4649FCD3DFFFDAD2C52EE570232414FA9DC80AF97FD736A55191C8C. USB port reversal is needed for the local API. On macOS use npm run ios with Xcode for further verification.

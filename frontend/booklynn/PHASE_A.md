# Booklynn · Phase A verification report

The Expo SDK 54 client lives alongside the existing Flutter app. This branch is for local development. The Flutter edits that were already present are outside the commit.

## Running locally

Use Node 24, npm, JDK 25, Maven and PostgreSQL 18. The API automatically runs Flyway at startup. Point it only at an isolated local database. The example uses PowerShell 7, a fresh cluster and randomly generated local credentials. Run it from the repository root in a terminal separate from the frontend.

```powershell
Set-Location backend/reading-sanctuary-api
$pg = 'C:/Program Files/PostgreSQL/18/bin'
$d = "$env:TEMP/booklynn-a-51479"
if (!(Test-Path "$d/PG_VERSION")) {
  if (Test-Path $d) { throw 'Check the existing data directory first' }
  [guid]::NewGuid().ToString() | Set-Content "$d.pw"
  & "$pg/initdb.exe" -D $d -U phasea -A scram-sha-256 --pwfile="$d.pw" -E UTF8 --locale=C
  if ($LASTEXITCODE) { throw 'initdb failed' }
}
& "$pg/pg_ctl.exe" -D $d status
if ($LASTEXITCODE) {
  & "$pg/pg_ctl.exe" -D $d -l "$d.log" -o "-p 51479 -h 127.0.0.1" start
  if ($LASTEXITCODE) { throw 'PostgreSQL failed' }
}
$env:SPRING_DATASOURCE_URL='jdbc:postgresql://127.0.0.1:51479/postgres'
$env:SPRING_DATASOURCE_USERNAME='phasea'
$env:SPRING_DATASOURCE_PASSWORD=Get-Content "$d.pw"
$env:APP_JWT_SECRET=[Convert]::ToBase64String([Security.Cryptography.RandomNumberGenerator]::GetBytes(64))
$env:SERVER_PORT='51482'
$env:SERVER_ADDRESS='127.0.0.1'
$env:BOOK_OBJECT_STORAGE_ENABLED='false'
$env:SPRING_CONFIG_IMPORT='optional:classpath:phasea.properties'
mvn.cmd spring-boot:run
```

The local signing secret changes on restart. Sign in again after restarting. Use disposable accounts. The database and the adjacent password file are in the local temporary folder. Stop the API before stopping the local database with `& "$pg/pg_ctl.exe" -D $d stop`.

From a second terminal at the repository root run the following.

```powershell
Set-Location frontend/booklynn
npm.cmd ci
npm.cmd run pwa
npm.cmd run serve
```

Open **http://localhost:51481**. Use localhost consistently because the API checks the exact browser origin. Chrome can install the app from this page. For live editing, stop the static server, clear the site worker and run `npm.cmd run web -- --port 51481`. For a hosted preview set EXPO_PUBLIC_API_URL to the HTTPS API including /api/v1 and configure APP_BROWSER_ORIGIN and APP_CORS_ALLOWED_ORIGINS to the exact web origin. Use separate origins on the same site for the Strict cookie. The production service has not received these changes.

## Native targets

- Android development with a connected device and Android Studio SDK 36 — `adb reverse tcp:51482 tcp:51482` then `npm run android`. For a standalone preview set EXPO_PUBLIC_API_URL to an accessible staging HTTPS endpoint and run `npx eas-cli build --platform android --profile preview` with an authorized Expo account.
- iOS simulator on macOS with Xcode — `npm run ios`. Signed development distribution requires Apple credentials, registered devices, an available bundle ID and an Expo project. Run `npx eas-cli build --platform ios --profile preview` once those are configured. Verify ownership of app.booklynn.reader before distribution.
- No store submissions or cloud builds were made. A JS bundle does not establish device compatibility.

### Android artifact

[ARM64 debug APK](android/app/build/outputs/apk/debug/app-debug.apk) is a local generated output. SHA-256 is `23568E12E9F27EDBDF8A6D89FAE8D75CF041D531F2E80110470CC1048E62327D`. Keep a copy before regenerating Android. There were no connected adb devices. For an authorized USB debugging device, with the local API running, use the following commands from frontend/booklynn.

```text
adb reverse tcp:51482 tcp:51482
adb install -r android/app/build/outputs/apk/debug/app-debug.apk
```

The APK is debug signed. It embeds the bundle but retains React Native developer support. If it requests Metro, run `adb reverse tcp:8081 tcp:8081` and `npx expo start --port 8081`. It cannot use the undeployed onboarding routes on production.

The first Windows builds failed on Ninja’s path limit. A short CMake staging folder and CMAKE_OBJECT_PATH_MAX=250 fixed this. The Expo plugin in plugins/withAndroidPaths.js reproduces these settings on Windows with a per-project temporary directory. Expo config resolution passed. A fresh regeneration using the plugin has not been built again. From a fresh checkout after npm ci, use PowerShell with Android Studio installed.

```powershell
$env:JAVA_HOME='C:/Program Files/Android/Android Studio/jbr'
$env:ANDROID_HOME="$HOME/AppData/Local/Android/Sdk"
$env:NODE_ENV='production'
$env:BOOKLYNN_BUNDLE_DEBUG='1'
npx.cmd expo prebuild --platform android --no-install
Set-Location android
.\gradlew.bat :app:assembleDebug '-PreactNativeArchitectures=arm64-v8a' --max-workers=2
```

## API and data audit

Repository configuration identified the Railway service accomplished-clarity. The read-only Neon inventory identified Booklynn with users, books, authors, bookshelves, collections, reading history and progress, annotations, notifications, media, goals and sync tables. The Spring service uses one configured datasource. Additional database routing was not established. No production credentials were copied, migrations executed remotely or real accounts used for verification.

Existing endpoints under /api/v1 include POST users/register, auth/login, auth/recovery-code and auth/recover, plus GET users/me and books. New browser/login and browser/logout POST routes use an HttpOnly Secure SameSite=Strict cookie, an explicit trusted origin and a session fingerprint header. Native bearer tokens use SecureStore. A failed login or expired JWT requires reauthentication. Existing recovery codes are generated on Home with the current password. Securely save the code before losing account access.

GET and PUT setup and GET setup/available use the authenticated JWT subject. V35 adds reader_setup with a unique optional username, optimistic revision, bounded step, completion flag and JSON preferences. A row lock and revision check serialize updates. The final transaction updates the profile, inserts a manual first book through BookService and marks setup complete. Author text goes into the description pending normalized author integration. No bookshelf record is created. Stale writes return 409. Reloading takes the server version. One interrupted save can wait in tab session storage or native SecureStore. Progress across signed-in clients is pulled on load or explicit reload. There is no real-time subscription.

V1–V35 succeeded on empty local PostgreSQL. Existing live migration checksums and production compatibility remain unverified. Review V35 before any deployment. No database reset or destructive migration is needed.

## Verification commands

From frontend/booklynn with the local services running, use the following. Integration and browser tests create disposable local accounts and books. Chrome must be installed.

```text
npm run check
npx eslint app src
npx expo install --check
npm test
npm run integration
node tests/catalogue.mjs
npm run browser
node tests/install.mjs
npx expo export -p android -p ios --output-dir dist-native
```

## 20-item tracker

A pass here covers only the stated local check. Partial rows still have acceptance criteria open. No item implies physical-device verification.

| # | Deliverable | Local status and evidence |
|---|---|---|
| 1 | Expo project | Pass. Web export loaded in Chrome at 390 × 844. |
| 2 | Daylight Study | Pass for web entry. Inspected the rendered landing page with Newsreader, Inter and IBM Plex Mono. |
| 3 | Evening Library | Partial. Switched appearance in Chrome and completed the flow. The appearance switch is saved locally. No full contrast audit. |
| 4 | Animated splash | Partial. Three.js hinged cover and branding sequence. Timing and native rendering need review. |
| 5 | Interactive landing | Partial. WebGL canvas and both routes exercised. Camera gesture quality needs device checks. |
| 6 | Registration and login | Pass locally. Created disposable accounts, signed out, signed back in and refreshed. Legal policy content and hardening remain open. |
| 7 | Password recovery | Partial. One-use code and replay rejection verified. No email delivery service, expiring link, deep link or old-token revocation. |
| 8 | 23-step onboarding | Partial. Automated all 23 screens, conditional skips in unit tests, reconnection and Home transition. No real referral service or import workflow. |
| 9 | Interactive sanctuary | Partial. Procedural room, settings, companion, lighting and plant controls. No realistic grain, full scene transitions, free planting or device benchmarks. |
| 10 | Automatic placement | Pass for the eight supplied assets. Unit tests check unique shelf slots and removal. |
| 11 | Two figurines | Pass for selection. The Reader and The Storykeeper both selected in Chrome. Original primitive models need art polish. |
| 12 | Animated avatar | Partial. Eighteen portraits, tap, drag, animated scaling and centering. Selected Fox with the next control. Rapid gestures and native accessibility untested. |
| 13 | Railway | Pending. Existing service identified. New endpoints have only run locally. |
| 14 | Neon | Pending. Read-only table inventory completed. V35 verified on local PostgreSQL only. |
| 15 | Cross-device sync | Partial. Two JWT sessions shared each confirmed revision. Stale writes rejected and second account isolated. No physical-device pair tested. |
| 16 | Authenticated Home | Pass locally. Profile and first library title appeared, including after re-login. This is a minimal handoff dashboard. |
| 17 | Android | Pass for ARM64 debug packaging. Gradle completed 290 tasks, apksigner verified v2, aapt confirmed API 24+ and the embedded JS bundle is 3,349,588 bytes. No phone launch or release signing. |
| 18 | iOS preparation | Partial. Expo config and Hermes bundle generated during development. No Apple signing, Xcode or device run. |
| 19 | Installable PWA | Pass for Chrome eligibility. Chrome reported zero installability errors in a fresh persistent profile. Offline signed-out reload passed. No OS installation or deployment. |
| 20 | Tests and report | Pass for local suite and this report. Full acceptance and hardware matrix outstanding. |

## Results and open issues

- TypeScript and Expo lint completed with no reported diagnostics. Expo dependency versions matched SDK 54. Five model tests passed. Local API checks covered anonymous rejection, signup, login, account isolation, two sessions, all saves, duplicate final submission, one book, username ownership, reset and replay rejection.
- Chrome automation covered registration, display mode switch, the 23-step path, both figurines, avatar change, manual book, retry after simulated network loss, authenticated refresh, logout, login and offline entry. The deliberate offline request logs ERR_INTERNET_DISCONNECTED. Chrome reported no installability errors and the cache contained no API paths.
- Live edition lookup passed with Persuasion by Jane Austen, /books/OL51681372M and cover 15097269. GET /api/v1/catalogue uses the [Open Library Search API](https://openlibrary.org/dev/docs/api/search) through Spring. Queries and cover requests leave the app. The server limits searches to one per second per process. Production needs fair per-user limits and provider review. No automatic spine extraction or attachment import.
- Expo exported Android and iOS Hermes bundles during development. The final Android APK includes the later catalogue and appearance changes. The iOS export predates these changes. The scene renders on changes and short animation frames. No frame-rate or memory measurements. Native notifications and permissions remain unverified. Browser reminders save preferences only.
- Security review remains open. Add server-side enforcement for all preference fields and required consents, app-specific auth rate limits, recovery session revocation and approved Terms and Privacy links. No cloud deployment, production migration, push or app-store action. npm audit reported 19 moderate and 6 high findings. An automatic non-forced fix encountered an active Gradle lock. Resolve and retest before release.
- Branch `feat/booklynn-phase-a`, implementation `c063d26` and follow-up `f9592ab`. Use `git log -3 --oneline` to identify the follow-up and report commits. No pre-existing Flutter edits were staged.


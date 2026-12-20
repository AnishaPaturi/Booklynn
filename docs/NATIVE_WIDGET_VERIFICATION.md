# Native widget verification

Branch `fix/native-widget-verification` incorporates main through `8b691f0`. Production, main, signing, Codemagic and IPA generation are on hold. The owner's report of a V45 deployment, database reset and working iPhone login supersedes earlier production observations. The prior database quota incident is historical.

## What failed

The iOS workflow enables the cloud library. The previous app shell used local-library eligibility to install the widget channel, receive pending taps and publish fresh reader, audio and shelf data. Cloud-mode iOS failed that condition. Widget registration and refresh now use native platform eligibility independently of folder and import policy. System-level signing failures can still prevent widgets from working.

Other fixes include account and kind validation, rejection of out-of-order envelope writes, guarded asynchronous catalog work, sign-out reload of the ninth widget, a default widget URL per kind, stricter route validation, native URL handling, cached listening artwork, an explicit missing-container screen, calendar-day arithmetic, expired Today data handling and a Settings diagnostic. Settings no longer guesses the installed count. The iOS background uses warm ivory, beige and oak, with espresso and walnut text, sage and terracotta accents. Reader and listening surfaces retain existing variants. Appearance and contrast still require device review.

## Inventory and acceptance matrix

The earlier eight-function list maps to nine registered kinds because listening shelf and listening controls are distinct. Reader includes progress, Today includes statistics, and voice includes recent recordings. No standalone journal or bookmarks kind was found. Android has additional layout resources for playback variants. Those are not independent registered providers. The two legacy Swift configuration wrappers do not create extra registrations in an App Intents build.

S, M and L are iOS system families. Android dimensions are declared minimum dp, with horizontal and vertical resize enabled. Each row has a Flutter publisher, a Swift implementation and a provider in the compiled Android debug manifest. Data and navigation below are code paths, not proof of native rendering. All rows require device acceptance.

| Kind / Android provider | Source and purpose | Appearance | Sizes iOS / Android | Tap destination | Refresh | Signed / physical |
|---|---|---|---|---|---|---|
| ReaderWidget / PdfReaderWidgetProvider | Currently reading PDF and EPUB, saved position | Cover, page, cached passage | ML / 250×250 | /reader/:bookId/:fileId or library | Catalog, progress, reader intents | Pending / pending |
| AudiobookNowPlayingWidget / AudiobookNowPlayingWidgetProvider | Playback state, timing and chapter | Artwork, progress, controls | SML / 180×110 | /audiobooks/:id/player or /listen/:bookId/:fileId | Player changes and audio intents | Pending / pending |
| AudiobookShelfWidget / AudiobookShelfWidgetProvider | Recent local and attached audio | Cached cover list | SML / 110×110 | Selected player or audiobooks | Library, playback and catalog | Pending / pending |
| ReadingStreakWidget / ReadingStreakWidgetProvider | Local check-ins and activity | Current streak and week | SML / 110×110 | /reading-activity | Check-ins and analytics | Pending / pending |
| TodayActivityWidget / TodayActivityWidgetProvider | Daily activity and local events | Reading and listening metrics | SML / 140×110 | /reading-activity | Activity, goals and day change | Pending / pending |
| ReadingGoalsWidget / ReadingGoalsWidgetProvider | Saved goals and progress | Configurable goal bars | SML / 140×110 | /statistics/goals | Goal summaries and configuration | Pending / pending |
| ReadingCalendarWidget / ReadingCalendarWidgetProvider | Dated activity | Day markers and month grid | SML / 140×110 | /reading-activity/calendar?date=YYYY-MM-DD | Streak, activity and calendar intents | Pending / pending |
| TranscriptWidget / TranscriptWidgetProvider | Saved voice notes and preview preference | Recent notes and recorder shortcut | SML / 180×115 | /voice-recorder or dictate query | Recording and transcript changes | Pending / pending |
| PersonalBookshelfWidget / PersonalBookshelfWidgetProvider | Shelf arrangement, decorations and figurines | Rendered static shelf | SML / 250×180 | /bookshelf/:id or /bookshelves | Shelf, size, theme, decor and figurine changes | Pending / pending |

## Data flow and limitations

Flutter repositories and account-local state feed the app shell, analytics publishers, audio and recorder. WidgetSnapshotService and IOSWidgetService send version 2 envelopes over `booklynn/launcher_widgets`. Each snapshot is replaced as one JSON value with kind, account ID, data version, update time, availability, theme and payload. iOS shares the group defaults and cached artwork. Android scopes preferences by account. The extension has no database credentials. The native host handles authorized image downloads. The credential is excluded from the tested playback snapshot. Legacy scalar keys still exist. There is no atomic multi-widget transaction. Cold start, deleted records, late asynchronous legacy writes, account changes, background audio, VoiceOver, accessibility scaling, private transcript visibility, dark and tinted rendering and offline behavior need physical verification. The native-only policy requires local file relinking and metadata-only sync before final rollout.

The iOS timeline requests another entry after about 15 minutes or shortly after local midnight, subject to WidgetKit scheduling. Reloads ask the OS to refresh. They do not guarantee immediate delivery. The extension uses cached state without keeping Flutter running. Test DST and timezone changes with actual activity on both sides of midnight.

## Signing evidence and supported workflow

The source host is `com.booklynn.app` with an iOS 15 minimum. The current extension is `com.booklynn.app.BooklynnWidgets` targeting iOS 17. Both entitlements declare `group.com.readingsanctuary.audiobooks`. The Xcode project embeds the extension in PlugIns. The December 17 unsigned archive in Downloads contains Runner and BooklynnWidgetsExtension, both targeting iOS 15, the expected bundle prefix, a WidgetKit extension point and the booklynn URL scheme. Neither bundle has an embedded provisioning profile. It is older than the target change. This verifies packaging only.

Apple describes [App Groups](https://developer.apple.com/documentation/xcode/configuring-app-groups), [capability availability](https://developer.apple.com/help/account/reference/supported-capabilities-ios/) and [Personal Team expiry](https://developer.apple.com/support/compare-memberships/). [Sideloadly](https://sideloadly.io/) offers removal of extensions before installation. Leave removal disabled. A free account does not guarantee that this particular shared group will survive signing. A private defaults suite cannot replace a provisioned shared container. If the extension survives but group access fails, only the open-app fallback can be relied upon. If the extension is stripped, use the installed app directly. No unsupported signing workarounds or paid services were used.

The pre-packaging check in `codemagic.yaml` runs `python3 tool/verify_widget_bundle.py --current build/ios/iphoneos/Runner.app`. For an existing unsigned IPA, omit --current when checking a legacy build. On a Mac inspect the actual re-signed extracted bundle with `python3 tool/verify_widget_bundle.py --signed /path/to/Payload/Runner.app`. This checks code signatures, embedded profiles, expiry, team and application IDs and group grants. Do not publish profiles, device identifiers or screenshots with private content. Repeat after every signing refresh until the workflow is established.

## Verification and iPhone checklist

- Flutter cloud-mode run passed 627 tests. Analysis returned 207 informational findings and no errors or warnings. Four Python source and archive contract tests passed. The Android debug APK built and aapt found all nine receivers. No attached Android device or configured emulator was available. The Flutter integration journey and launcher UI were not run.
- Added a native XCTest covering empty, foreign, matching, malformed, wrong-kind and newer-schema data. Swift compilation, XCTest, iOS release, signed extension inspection and device behavior are unverified on Windows. Codemagic has not been triggered. No new IPA was created.

When an independently approved build is available, use the existing Sideloadly installation workflow and keep the same account and identifiers. Preserve local files and backup before any reinstall. Do not uninstall to troubleshoot.

1. Use iOS 17 or later. Check Settings → Home-Screen Widgets for shared access and installed count. Check the gallery for all nine names and add each declared size. Confirm previews, light and dark appearance, tint, larger text and clipping. Record the build number and iOS version.
2. Start with a fresh account. Confirm all widgets show empty states with no prior user's titles, covers, recordings or goals. Open each cold, backgrounded and foregrounded. Verify native navigation and safe missing-record handling.
3. Open PDF and EPUB files, advance pages, return home, turn cached pages and compare the reopened position. Try unavailable files and offline use. Check the exact destination and cover.
4. Start and pause an M4B, change chapter and speed, seek, lock the screen and use playback controls. Compare elapsed, remaining, chapter and cover. Open a different title from Listening Shelf. Repeat with the host terminated and document which actions require the app.
5. Log reading and listening, edit a goal, check the week and streak, cross local midnight and change timezone. Check calendar month navigation, selected day and goal selection.
6. Save a voice note, hide previews, test the recorder shortcut and microphone denial. Confirm no unsolicited recording. Rearrange books, move a figurine, change decor and verify the selected shelf snapshot and tap target.
7. Delete and restore a book, go offline, reconnect, sign out, then sign in as another user. Confirm no stale private data, including artwork. Repeat on Android after resize and launcher restart.
8. Re-sign before expiry and repeat gallery, diagnostics, content, links and account isolation. Record whether app and extension profiles and the shared group survived. Capture only redacted evidence.

## Backend regression check

All 252 Maven tests passed with no skips against the isolated local PostgreSQL test schema through V45. The original local schema has a V44 checksum discrepancy and was left untouched. These tests do not establish production migration readiness or physical device synchronization.

## Free Apple ID follow-up

[Apple's capability table](https://developer.apple.com/help/account/reference/supported-capabilities-ios/) includes App Groups in the Apple Developer column. [Personal Team limits](https://developer.apple.com/help/account/basics/about-your-developer-account) include seven-day provisioning. [Sideloadly](https://sideloadly.io/) supports free accounts and can remove PlugIns. Keep the widget extension enabled and avoid changing identifiers during refresh. The signed host and extension must retain access to group.com.readingsanctuary.audiobooks.

Both local archives had one WidgetKit extension and neither contained provisioning profiles. The v16 archive passed --current with host iOS 15 and widget iOS 17. The older archive has both minimums at 15. Neither proves the latest changes run on a device.

From frontend/reading_sanctuary_app, inspect an existing signed copy locally with Python and OpenSSL. Do not upload profiles or device IDs.

    python -B tool/verify_widget_bundle.py "path/to/signed.ipa" --profiles

This checks CMS integrity, profile dates, team, bundle grants, exact group and at least one common provisioned device. It cannot establish Apple trust, the specific phone, executable entitlements or actual shared container access. Use the macOS --signed check and phone checklist above. Five contract tests passed and a temporary local CMS fixture decoded successfully on Windows.

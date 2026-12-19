# Booklynn implementation register

Branch `fix/inline-reader-audio` includes upstream through `a932f59`. Newer upstream work superseded the isolated prototype based on faf5cc6. The integrated branch retains upstream music, Discover, shelf studio, asset catalogue, streaming and V44 migration. The base includes the iOS upload recovery, transfer validation and durable book preparation work. No production migration, paid audio generation or signing was run.

## Changes and acceptance status

| Area | Status | Evidence and remaining work |
| --- | --- | --- |
| BL-001 and BL-002 | Partially implemented | Retained upstream library toolbar and labels. Retained existing scanner. Verify iOS bookmarks, denied access, nested selections and relaunch on device. |
| BL-003 | Partially implemented | Retained upstream recovery map typing and reader navigation fixes. Existing chunk and recovery tests cover interrupted work. A real 964 MB transfer and server durability rehearsal remain outstanding. |
| BL-004 | Implemented, native device verification pending | The audio widget routes relative API images through authenticated loading, restricts credentials by origin and resolves moved iOS artwork files. Existing embedded tag readers and local fallback remain. Verify imported and synced MP3 and M4B artwork in Audio and player. Lock-screen coverage remains unverified. |
| BL-005 | Partially implemented | This branch corrects browser MIME types for stored audio and duration probes using Blob slices. Full streaming, seeking and codec verification remains open. |
| BL-006 | Implemented, native device verification pending | The reader suppresses duplicate Flutter and EPUB bridge gestures and cancels pending single taps. Check PDF and EPUB selection, day/night and fullscreen gestures on iOS. |
| BL-007 | Partially implemented | Reader toolbar and fullscreen speaker controls, regular autoplay and resume, revocable consent by account and book, verified source slices, local analysis cache and one-section lookahead. EPUB uses chapters. PDF uses text-bearing pages. Multi-Voice uses Gemini for attribution and installed speech voices for rendering. Requires two language-compatible voices. Live provider, EPUB page following, voice continuity across sessions and native audio interruptions remain unverified. No OCR or timed word alignment added here. |
| Reader music | Implemented, native device verification pending | Choose local music, loop and adjust playback in the reader. Test native audio mixing. |
| Journal and recorder | Implemented, native device verification pending | Removed nested Journal bottom bar. Recorder requests microphone permission natively on iOS, repairs relocated paths and resumes paused playback without reloading. |
| Shelves and inspection | Partially implemented | Recessed cabinets replace pill planks. Classic shelf detail places figures by tier and horizontal slot. Drag reorder uses the existing edit workflow. The branch retains upstream hybrid display, transfers, artwork and 360° inspection controls. Check server conflicts, crowded shelf capacity, remote persistence and native gestures. |
| Decorations and characters | Partially implemented | 30 upstream illustrations and a tessellated articulated character with editable appearance, poses, backend save and instruction preview. No automatic image-to-rig generation, imported model editor or full 3D ornament collection. Verify AI operations with configured gateway. |
| Discover | Partially implemented | Catalogue search, AI query assistance, fallback and library actions inherited from main. Verify live service limits, series completeness and matching against signed-in libraries. |
| Onboarding | Partially implemented | This branch retains the persisted 24-step path. Added goal-dependent shelf fill, wall, lighting and decoration changes, keyboard-aware actions, weekly controls, ten-year projections and zero-goal handling. The shorter guide flow, first-book catalogue and reminder permission journey are incomplete. |
| Wider master specification | Partially implemented | This branch does not certify the other screens, native widget suite, cross-format alignment, multi-database migration, deployment or onboarding parity. |

## Rendering and shared placement

The audit found a Flutter projected painter, a separate TypeScript scene and no bundled rigged glTF, GLB, FBX or VRM character. The proof of concept uses Flutter Canvas and vector_math for parametric geometry, perspective projection, depth-sorted polygons and linked arm and leg transforms. This keeps the existing Flutter Studio editable without a continuously running 3D engine. The model is original procedural geometry. No paid model, asset download, new image provider or new database migration was added. The licensing provenance of the pre-existing decoration art was not independently established.

Six joint controls, material colors, expressions, yaw, scale, pose and accessories feed the shared renderer. The shelf preview and W08 snapshot share figure geometry, tier capacity, decor gap boundaries and horizontal figure slot conversion. The snapshot fits objects within a bounded three-tier canvas. The interactive cabinet still scrolls. PNG export captures the visible detail area. Snapshot cover rendering uses available cached bytes or supported local artwork. No new external storage is needed. The upstream native widget changes are included. Actual OS installation, refresh, signing, entitlement support and widget interaction remain unverified.

The proof of concept does not implement GLB import, skinned clothing, arbitrary linked models, inverse kinematics, AI image-to-rig conversion, full skeletal articulation, realistic edge contacts or unrestricted placement. A production renderer choice awaits native validation. No native performance budget or visual parity claim has been made. The current AI gateway requires server configuration. The local test suite used no paid AI services. Cloud generation costs and provider availability remain unverified.

## Spine evidence

The old loader returned ID-derived colors before sampling and stored that fallback in memory. The revised provider loads available device, data URI, browser and network artwork, checks origin before adding authentication, caches by cover revision and supplies the rainbow comparator. The shelf uses bands, type and an emblem instead of a compressed cover strip. Saved artwork bypasses automatic palette sampling on display. Palette extraction can still fall back when the browser blocks a remote image or the device file is unavailable.

The eight titles were Twisted Love, Terms and Conditions, Delicate, Defy Me, Pen, Curve Ball, Bone Year and God of Fury. No edition-matched spine was confirmed from the Commons searches. Some lookups failed. No physical photo or genuine jacket extraction was verified for those titles. Designed fallback generation passed for all eight. The four-corner transform is covered separately by a geometry test. Neither test proves authenticity. User uploads stay private by default. Sharing requires opt-in and a valid ISBN.

## Reproducing the checks

From `frontend/reading_sanctuary_app` prepare the ignored environment file as in Codemagic, then run

```powershell
flutter pub get
flutter analyze --no-pub --no-fatal-infos
flutter test --no-pub --concurrency=6 -r expanded
flutter build web --debug --no-pub --no-wasm-dry-run
```

Testing the earlier prototype applied its V44 to the default localhost schema. Current main has a different V44 checksum. Its normal Flyway validation fails in that schema. The branch includes only the upstream V44. An isolated local schema (`booklynn_reader_check_947e134`) passed all 44 migrations and 234 Maven tests, with no repair or reset of the original history. Do not alter migration history. Rehearse on a fresh isolated schema. Run Maven tests from `backend/reading-sanctuary-api`. Review the additive V44 opt-in spine migration and visual assets domain SQL in isolation before deployment. Verify backups and existing Flyway history first. Deploy compatible Spring endpoints before testing remote shelf and AI operations. For the complete file list use `git diff --name-only a932f59..HEAD`.

After web acceptance use the existing Codemagic `ios-sideloadly` workflow and its unsigned IPA. Test with the actual iPhone and the same account before and after an update. No native build was produced in this Windows session.


## Integrated commit history

- `60bf48d` contains reader, voice, audio, shelf, spine, Journal and onboarding fixes.
- `8771456` incorporates upstream widget and onboarding state.
- `2a9400b` keeps Journal navigation singular and restores access to existing saved onboarding step indexes.
- `0d31b7a` incorporates the upstream W01–W08 implementation.

To regenerate the local shelf fixture, run `flutter test --no-pub --dart-define=EXPORT_SHELF_FIXTURE=true test/features/bookshelf/bookshelf_widgets_test.dart`. The fixture is written to `build/shelf-fixture.png`. It uses test records only and is not bundled as library content.

- `f4becbf` shares the articulated figure geometry and shelf placement with snapshot and PNG rendering. It also separates goal summaries from widget publishing.
- `7734c45` prevents late download callbacks from restoring cancelled jobs. The regression test waits for the worker to finish.

## Integrated verification

Flutter analysis reported 180 informational findings with no errors or warnings. The debug web build passed. Headless Chrome initialized Flutter on the onboarding route at 390×844 and 1280×900. These are startup checks only. One 900×620 fixture with two figures, books and a plant was visually inspected. One Windows test export took 402 ms and produced 233755 bytes. This is a single observation, not a device benchmark. The complete visual acceptance matrix and live provider checks remain open.

All 604 distinct Flutter tests passed across split runs. The concurrent run stalled at 600 while the four-corner crop test was active and was stopped. The complete phase1_to_5_spine_decor_test.dart file passed separately (9 tests). A five-worker rerun excluding only that crop test passed 603 tests. The cause of the intermittent stall remains unconfirmed.

## R02 and figurine verification after 0cf3d58

Each linked listing supports the title and reference ISBN. Library match requires the actual account record. The tests create temporary book objects only. No artwork was applied to an account.

| Reference edition | ISBN | Catalogue and checksum | Library match | Genuine spine | Designed PNG | PNG on 3D spine face |
|---|---|---|---|---|---|---|
| [Twisted Love](https://www.bloombooks.com/9781728274867-twisted-love-tp.html) | 9781728274867 | Confirmed | Pending | Pending evidence | Passed | Passed |
| [Terms and Conditions](https://www.raincoastgroup.com/item/9781737507734) | 9781737507734 | Confirmed | Pending | Pending evidence | Passed | Passed |
| [Delicate Escape](https://www.sourcebooks.com/9781464241581-delicate-escape-standard-edition-tp.html) | 9781464241581 | Confirmed | Pending | Pending evidence | Passed | Passed |
| [Defy Me](https://shop.scholastic.co.uk/products/Defy-Me-Tahereh-Mafi-9781405291798) | 9781405291798 | Confirmed | Pending | Pending evidence | Passed | Passed |
| [Pen Pal](https://atlanticbooks.com/collections/brand-store-pan-macmillan-fiction/products/pen-pal-9781035076994?_fid=a5756a390&_pos=112&_ss=c) | 9781035076994 | Confirmed | Pending | Pending evidence | Passed | Passed |
| [Curveball](https://books.google.com/books/about/Curveball.html?id=62jT0AEACAAJ) | 9781962575133 | Confirmed | Pending | Pending evidence | Passed | Passed |
| [Bone Year](https://books.google.com/books/about/Bone_Year.html?hl=en&id=K98h0gEACAAJ&output=html_text) | 9798991604468 | Confirmed | Pending | Pending evidence | Passed | Passed |
| [God of Fury](https://www.sourcebooks.com/9781464237409-god-of-fury-standard-edition-tp.html) | 9781464237409 | Confirmed | Pending | Pending evidence | Passed | Passed |

### Evidence by stage

- **Edition identification**. The eight reference checksums and listings match. The client checks source metadata for the actual library ISBN. The test rejects a different ISBN for the same title. A community contribution or matching metadata does not establish visual authenticity. Users must confirm the complete crop and edition before applying artwork.
- **Automatic discovery**. Exact ISBN and spine searches limited to Wikimedia Commons returned no indexed result for any of the eight. The app request and ranking logic were tested with fixtures. No live authenticated catalogue test. Genuine artwork is pending evidence for all eight.
- **Physical photo**. Pending evidence for all eight. The supplied JPEG shows a screen with a shelf and no readable edition identifier.
- **Internet screenshot**. Pending evidence for all eight. A synthetic jacket with strong vertical seams passed in normal and rotated orientation. The optional detector suggests a pair of edges and can miss angled, low contrast or busy sources. Adjust the four corners manually before saving.
- **Perspective and lighting**. Synthetic homography, crossed-corner rejection and decoded PNG colour checks passed. The brightness control applies the same bounded RGB gain to preview and output. No automated glare recovery, curved surface dewarping or real photo acceptance claimed.
- **Designed fallback**. PNG generation passed for all eight corrected reference records. Designed art is separate from source evidence.
- **3D texture**. The eight PNGs were each bound to the transformed spine face of the book viewer. Physical-device and authentic texture inspection remain pending.
- **Cross-device synchronization**. Pending an authenticated two-device test. Check stored bytes, provenance, placement and updated rig after an offline edit and reconnection.

### Figurine editing and transfer tests

The gateway requests sparse edits. Flutter validates supported fields before preview, requests permission before sending text and stores accepted edits in the undo history. Signed-out keyword previews are explicitly local. Users can sample a photo locally and assign colours. A reference photo does not generate a mesh. Tests cover patch preservation, invalid input, preview, cancel and apply. A live provider, native photo picker, advanced character generation and rig synchronization remain unverified.

The 964 MiB synthetic stream passed with a mock HTTP endpoint, 121 bounded chunks and an independently computed checksum. Reproduce with `flutter test --no-pub --dart-define=STRESS_AUDIO_UPLOAD=true test/features/library/chunked_book_upload_test.dart`. Actual audiobook decoding, storage, interrupted device uploads and playback still require end-to-end verification.

Commits `edca1e0` and `26af127` cover the shelf and upload changes. The full run passed 608 Flutter tests. After the final ISBN, crop and texture changes the bookshelf suite passed 55 tests. All five chunked upload tests passed in stress mode. Maven passed 234 tests on the isolated schema. Final analysis reported 180 informational findings and no warnings or errors. The debug web build passed and Chrome initialized the onboarding route at 390x844 and 1280x900. Signed-in workflows and native verification remain open. No IPA generated.

## Local verification after eb18f6a

- **Deployment boundary**. Local commits `1149179` and `74f0498` are held off main to preserve production. No new IPA, plan change or migration. Read the [storage recovery plan](BOOKLYNN_STORAGE_PLAN.md).
- **Live gateway**. Before the production hold a disposable account returned HTTP 200 with provider status FAILED and fallbackUsed true. This is a failed AI acceptance check. No confirmed provider-specific cause. Local improvements accept fenced JSON, handle invalid or empty responses and allow additional output space. They have no live verification. No provider secrets were copied to the app or local machine.
- **Production storage**. The first live shelf was visible from a second session. Figurine and M4B writes returned 500. Railway recorded the Neon size limit twice. The disposable test account deletion returned 204. Production binary cleanup was not independently verified. The local error handler maps recognized storage exhaustion to HTTP 507.
- **Local sync**. Two independent HTTP sessions registered distinct device IDs in one account. Session B read session A's shelf and rig and changed its position and name. Session A's stale version was rejected with 409. The newer data survived. The previous sync publisher emitted Java text for timestamped records. The corrected publisher now emits JSON. Session B parsed the created book and ISO timestamp through sync pull. Older API clients omitting expectedVersion retain legacy behavior. Physical cross-device and offline-to-online journeys remain unverified.
- **Flutter**. A refresh action retrieves figurines. Pending local drafts survive refresh. Applying a draft retries its save. Stale writes offer Save a copy. There is no claim of automatic background conflict resolution.
- **Real files**. Two isolated loopback runs used a playable AAC M4B made from repeated original narration with an embedded JPEG. The file was 1,012,960,863 bytes in 242 chunks. After the second chunk the client signed in again and verified the acknowledged offset. Both runs confirmed the book, checked three 1 KiB ranges, compared complete SHA-256 digests, decoded the first eight seconds and matched the original JPEG. The rebuilt server also passed the JSON sync check. The local cleanup queue and matching large asset count both reached zero. The test script is [local_audio_sync.py](../backend/reading-sanctuary-api/qa/local_audio_sync.py).
- **Regression checks**. 236 Maven tests on the isolated schema, 56 focused Flutter bookshelf tests and zero analyzer warnings or errors with 180 informational findings. No native test claim.
The complete Flutter regression run passed all 609 tests.

## Native widgets and current storage policy

The [widget verification report](NATIVE_WIDGET_VERIFICATION.md) documents the nine native kinds, release-mode fixes and outstanding device checks. The [native-only storage policy](NATIVE_ONLY_STORAGE_POLICY.md) supersedes earlier object-storage proposals. Prior cloud storage measurements predate the owner-reported reset. No migration, deployment or IPA was initiated in this batch.

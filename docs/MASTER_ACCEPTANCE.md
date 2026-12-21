# Booklynn acceptance register

The supplied list contains 348 numbered requirements. Check an item only after recording acceptance evidence. Source changes alone do not establish acceptance. Historical imports remain on hold.

## Integration checkpoint

Work started from integration/p1-native-storage at 890a2d4. At the branch audit, origin/main was an ancestor and the integration branch had 56 additional commits. Of 20 remote branches, only fix/widget-network-probe and native-local-storage had commits outside this history. Selected reader and progress fixes were reconciled individually. The network probe was excluded. Attaching a file preserves completed status until a reading session begins.

## Local verification for 641d451

The branch comparison above covers P10.01 and P10.02. The following checks cover the local checkout only.

| Items | Evidence |
| --- | --- |
| P0.18, P0.19, P3.13 | Flutter gallery tests decoded all sheets, checked unique names and rendered 109 distinct previews. The device check is tracked by P0.21. |
| P0.04, P10.09, P10.10 | The full Flutter unit and widget suite passed all 636 tests. The device integration suite remains separate. |
| P10.07, P10.08 | Flutter analysis reported zero errors, zero warnings and 320 informational findings. |
| P10.11 | Maven ran 256 tests without failures, errors or skips against an isolated local PostgreSQL schema. |
| P10.18 | All five Python widget bundle contract tests passed on fixtures. Live signing is tracked separately. |

## Implementation notes and limits

- P0 and P3. The studio exposes search and browsing above the preview. The gallery test decodes the five sprite sheets and renders 109 previews. It cannot establish signed-device rendering or fidelity to the two reference videos.
- P1. Pending audiobook metadata, playback and journal work uses per-account preference keys. Local records supply the payload. Retries run on startup, resume and bounded backoff. Journal rows are keyed by user, book and entry in V48. Deletion markers prevent stale bookmark recreation. A track must be present and fingerprinted before a bookmark can be replayed.
- P1 and P6 media handling. Reference photos use local palette extraction. Legacy jacket, inspection and shared spine uploads are disabled by default and the photo analysis endpoint is removed. The synthesis endpoint returns audio to the device without populating the database audio cache. Existing remote records have not been removed. Replaying a segment on another phone or after clearing the local cache may require fresh generation and approval.
- P1 recovery. Settings provides local snapshots of managed books, audio, recording files, voice and library catalogs and audiobook stores. Copies are stored inside the same installation. Restore fills missing files and missing catalogs. It does not merge existing catalogs or restore a device after uninstall. File selection for relinking compares full SHA-256 digests. The exported manifest contains titles and fingerprints and excludes paths. Verify available space before large backups.
- P2 and P4. Shared navigation uses bundled Nunito. Catalogue searches validate ISBN checksums, filter mismatched results and compare ISBN-10 and ISBN-13 equivalents. Titles alone no longer identify owned editions.
- P5 and P6. Reader settings expose PDF reflow, which follows extracted text with a manual scroll grace period and provides a return to original pages. Scanned pages need a text layer. EPUB CSS honors disabled hyphenation. Verify theme gestures, spoken offsets, interruptions and cross-format alignment on devices.
- P7. Calendar reconciliation uses local day buckets and deduplicates event IDs. It can fall back to local activity on a failed monthly request. Aggregated server totals cannot identify every overlapping event. Recorder routing carries book and position, and metadata retries include renames.
- P8. There are nine registered widget types. Without shared storage the iOS widget offers a private-data-free shortcut. Signing must grant shared access to both targets for live data. Four additional distinct widget specifications were not supplied. The iOS notification bridge requests permission and checks ownership. Signed installation remains unverified.
- P9. The source declares 17 database targets. Mirror calls were found for catalogue, visual assets, statistics, preferences and reading progress. Other repositories use the primary database unless independently routed. Health checks report matched database sizes, distinct from the Neon project quota or proof of write routing. Check the existing V44 checksum discrepancy separately before rollout. No applied migration was rewritten.
- P10. The unsigned Codemagic workflow stamps and checks the full revision on the host and widget before and after packaging. This does not verify a signed IPA. Release requires a clean approved revision, validated migrations, physical devices, and user acceptance.

## P0 — Critical issues and regressions

- [ ] P0.01 — Fix Railway backend crash caused by Neon storage limits.
- [ ] P0.02 — Restore signup and login on iPhone.
- [ ] P0.03 — Verify persistent login after application restart.
- [x] P0.04 — Resolve remaining Flutter regression test failures.
- [ ] P0.05 — Fix iOS widget shared storage unavailable error.
- [ ] P0.06 — Fix widgets displaying incorrect or empty information.
- [ ] P0.07 — Fix widget deep links opening incorrect screens.
- [ ] P0.08 — Fix personal bookshelf widget rendering.
- [ ] P0.09 — Verify widget compatibility with Sideloadly free signing.
- [ ] P0.10 — Fix EPUB reading progress persistence.
- [ ] P0.11 — Fix PDF reading progress persistence.
- [ ] P0.12 — Fix EPUB day/night theme switching.
- [ ] P0.13 — Fix duplicate EPUB, PDF and audiobook edition merging.
- [ ] P0.14 — Fix standard TTS playback regressions.
- [ ] P0.15 — Fix AI multi-voice narration regressions.
- [ ] P0.16 — Fix synchronized narration highlighting.
- [ ] P0.17 — Fix incorrect page counts and progress percentages.
- [x] P0.18 — Fix the missing gallery containing 109 figurine presets.
- [x] P0.19 — Verify figurine artwork assets actually render.
- [ ] P0.20 — Fix decorated bookshelf rendering and persistence.
- [ ] P0.21 — Verify all critical fixes on a physical iPhone.

## P1 — Native-only storage and synchronization

- [ ] P1.01 — Convert Booklynn into a native-only application.
- [ ] P1.02 — Retire public web application access.
- [ ] P1.03 — Store EPUB files exclusively on the device.
- [ ] P1.04 — Store PDF files exclusively on the device.
- [ ] P1.05 — Store audiobook files exclusively on the device.
- [ ] P1.06 — Store voice recording audio exclusively on the device.
- [ ] P1.07 — Store custom figurine models and textures locally.
- [ ] P1.08 — Prevent binary media uploads to Railway and Neon.
- [ ] P1.09 — Prevent binary media from being disguised as Base64 metadata.
- [ ] P1.10 — Establish account-specific local storage directories.
- [ ] P1.11 — Ensure imported files survive application restarts.
- [ ] P1.12 — Ensure imported files survive application updates.
- [ ] P1.13 — Implement SHA-256 fingerprinting for imported files.
- [ ] P1.14 — Register file fingerprints with the backend.
- [ ] P1.15 — Associate multiple formats with the same book.
- [ ] P1.16 — Prevent duplicate imports of identical files.
- [ ] P1.17 — Relink missing local files without creating duplicate books.
- [ ] P1.18 — Preserve completed reading history when attaching new formats.
- [ ] P1.19 — Support Android content URI recovery.
- [ ] P1.20 — Support folder scanning and bulk imports.
- [ ] P1.21 — Preserve edition-specific metadata.
- [ ] P1.22 — Migrate existing local files without losing progress.
- [ ] P1.23 — Persist audiobook tracks in permanent device storage.
- [ ] P1.24 — Generate and backfill audio track fingerprints.
- [ ] P1.25 — Register standalone audiobook metadata.
- [ ] P1.26 — Implement backend audiobook progress endpoints.
- [ ] P1.27 — Implement Flutter audiobook synchronization services.
- [ ] P1.28 — Integrate synchronization into audiobook imports.
- [ ] P1.29 — Connect audiobook metadata synchronization provider.
- [ ] P1.30 — Integrate synchronization hooks into the audiobook player.
- [ ] P1.31 — Connect playback progress synchronization provider.
- [ ] P1.32 — Protect synchronization against account switching.
- [ ] P1.33 — Implement persistent offline retry queues.
- [ ] P1.34 — Automatically retry failed audiobook registrations.
- [ ] P1.35 — Synchronize listening positions across devices.
- [ ] P1.36 — Synchronize playback speed and completion status.
- [ ] P1.37 — Synchronize audiobook bookmarks.
- [ ] P1.38 — Synchronize listening history.
- [ ] P1.39 — Prevent older progress from overwriting newer progress.
- [ ] P1.40 — Resolve concurrent playback synchronization conflicts.
- [ ] P1.41 — Save voice recordings in permanent local storage.
- [ ] P1.42 — Register voice note metadata without uploading audio.
- [ ] P1.43 — Synchronize transcripts and timestamps.
- [ ] P1.44 — Retry failed voice note registrations.
- [ ] P1.45 — Synchronize voice note edits and deletions.
- [ ] P1.46 — Associate voice notes with the correct book and location.
- [ ] P1.47 — Synchronize reading bookmarks and highlights.
- [ ] P1.48 — Synchronize annotations and journal notes.
- [ ] P1.49 — Implement local library backup.
- [ ] P1.50 — Implement backup restoration.
- [ ] P1.51 — Export a local media fingerprint manifest.
- [ ] P1.52 — Identify files missing on another device.
- [ ] P1.53 — Provide an interface to relink missing files.
- [ ] P1.54 — Prevent accidental deletion of original imported files.
- [ ] P1.55 — Synchronize trash and restoration operations.
- [ ] P1.56 — Implement safe local storage cleanup.
- [ ] P1.57 — Fix reading calendar activity reconciliation.
- [ ] P1.58 — Fix notification permissions and delivery.
- [ ] P1.59 — Fix audiobook player layout issues.
- [ ] P1.60 — Verify native storage and synchronization end to end.

## P2 — UI, UX and theme refinements

- [ ] P2.01 — Apply a consistent theme across every screen.
- [ ] P2.02 — Maintain consistent typography and heading hierarchy.
- [ ] P2.03 — Fix inconsistent padding, spacing and margins.
- [ ] P2.04 — Fix overflowing and clipped text.
- [ ] P2.05 — Fix bottom navigation layout and spacing.
- [ ] P2.06 — Hide navigation where immersive reading or playback requires it.
- [ ] P2.07 — Improve home dashboard layout.
- [ ] P2.08 — Improve currently reading cards.
- [ ] P2.09 — Improve book details popups.
- [ ] P2.10 — Improve library grid and list layouts.
- [ ] P2.11 — Improve audiobook player artwork visibility.
- [ ] P2.12 — Fix reading calendar header clipping.
- [ ] P2.13 — Improve empty states.
- [ ] P2.14 — Improve loading animations and skeleton screens.
- [ ] P2.15 — Restore missing screen transition animations.
- [ ] P2.16 — Improve error messages and recovery actions.
- [ ] P2.17 — Prevent accidental taps and duplicate actions.
- [ ] P2.18 — Ensure responsive layouts across iPhone and Android sizes.
- [ ] P2.19 — Verify dark mode across all screens.
- [ ] P2.20 — Improve accessibility, contrast and touch targets.
- [ ] P2.21 — Remove unnecessary 3D elements outside approved areas.
- [ ] P2.22 — Finalize splash screen and onboarding animations.

## P3 — Bookshelves, figurines and 3D rendering

- [ ] P3.01 — Improve realistic 3D bookshelf rendering.
- [ ] P3.02 — Improve wood textures, lighting and materials.
- [ ] P3.03 — Render authentic book spines.
- [ ] P3.04 — Render realistic book thickness and dimensions.
- [ ] P3.05 — Support multiple shelf levels.
- [ ] P3.06 — Remove artificial book rendering limits.
- [ ] P3.07 — Implement collision-aware book arrangement.
- [ ] P3.08 — Improve dragging books between shelves.
- [ ] P3.09 — Implement smooth book placement animations.
- [ ] P3.10 — Implement both previously supplied bookshelf video references.
- [ ] P3.11 — Preserve shelf arrangements across devices.
- [ ] P3.12 — Support decorated empty bookshelves.
- [x] P3.13 — Restore all 109 existing figurine presets.
- [ ] P3.14 — Fix figurine asset loading and rendering.
- [ ] P3.15 — Ensure individual figurine placements have unique identities.
- [ ] P3.16 — Improve literary-character figurines.
- [ ] P3.17 — Support custom figurine creation.
- [ ] P3.18 — Improve clothing and accessory customization.
- [ ] P3.19 — Improve limb positioning and posing.
- [ ] P3.20 — Support sitting on shelf edges with hanging legs.
- [ ] P3.21 — Implement conversational AI figurine editing.
- [ ] P3.22 — Implement reference-photo-based figurine customization.
- [ ] P3.23 — Implement reliable undo and redo.
- [ ] P3.24 — Preserve figurine version history and approved designs.
- [ ] P3.25 — Support plants, candles, ornaments and bookends.
- [ ] P3.26 — Synchronize shelf decorations and figurine configurations.
- [ ] P3.27 — Optimize rendering performance for large bookshelves.
- [ ] P3.28 — Generate accurate bookshelf widget snapshots.

## P4 — Book discovery, covers and spine engine

- [ ] P4.01 — Improve title and author search.
- [ ] P4.02 — Improve ISBN lookup accuracy.
- [ ] P4.03 — Verify physical ISBN barcode scanning.
- [ ] P4.04 — Automatically identify book editions.
- [ ] P4.05 — Automatically discover book series.
- [ ] P4.06 — Automatically identify series reading order.
- [ ] P4.07 — Retrieve edition-correct front covers.
- [ ] P4.08 — Retrieve edition-correct back covers.
- [ ] P4.09 — Retrieve authentic spine artwork.
- [ ] P4.10 — Extract embedded EPUB covers.
- [ ] P4.11 — Extract embedded audiobook covers.
- [ ] P4.12 — Improve PDF cover extraction.
- [ ] P4.13 — Support physical book spine photography.
- [ ] P4.14 — Automatically detect the spine in uploaded photographs.
- [ ] P4.15 — Correct perspective distortion and lighting.
- [ ] P4.16 — Support cropped internet-image spine references.
- [ ] P4.17 — Refine acquired spine images into clean digital artwork.
- [ ] P4.18 — Generate clearly identified non-authentic fallback spines.
- [ ] P4.19 — Maintain consistent visual quality across acquisition methods.
- [ ] P4.20 — Automatically place newly imported books onto selected shelves.
- [ ] P4.21 — Improve Discover catalogue metadata quality.
- [ ] P4.22 — Prevent duplicate catalogue entries.
- [ ] P4.23 — Support authorized Telegram catalogue metadata and deep links.
- [ ] P4.24 — Verify source permissions before automated content forwarding.
- [ ] P4.25 — Ensure Discover does not store book or audiobook binaries.

## P5 — EPUB and PDF reading experience

- [ ] P5.01 — Verify EPUB rendering across different book structures.
- [ ] P5.02 — Verify PDF rendering across different document sizes.
- [ ] P5.03 — Improve EPUB chapter navigation.
- [ ] P5.04 — Improve PDF page navigation.
- [ ] P5.05 — Implement accurate global EPUB reading positions.
- [ ] P5.06 — Restore exact reading position after reopening.
- [ ] P5.07 — Preserve reading position after changing themes.
- [ ] P5.08 — Preserve reading position after changing font sizes.
- [ ] P5.09 — Preserve reading position after changing screen orientation.
- [ ] P5.10 — Implement reliable double-tap day/night switching.
- [ ] P5.11 — Improve font, margin and line-spacing controls.
- [ ] P5.12 — Improve immersive fullscreen reading.
- [ ] P5.13 — Implement reliable PDF text reflow.
- [ ] P5.14 — Improve PDF dark mode and contrast.
- [ ] P5.15 — Improve text selection.
- [ ] P5.16 — Implement persistent highlights.
- [ ] P5.17 — Implement persistent bookmarks.
- [ ] P5.18 — Implement persistent annotations.
- [ ] P5.19 — Associate voice notes with exact reading locations.
- [ ] P5.20 — Implement automatic page turning.
- [ ] P5.21 — Improve reader search and chapter discovery.
- [ ] P5.22 — Handle scanned PDFs and unavailable text gracefully.
- [ ] P5.23 — Improve large-file loading performance.
- [ ] P5.24 — Ensure complete offline reading functionality.
- [ ] P5.25 — Verify reading progress across devices and formats.

## P6 — Audiobooks, TTS and AI narration

- [ ] P6.01 — Improve audiobook import speed.
- [ ] P6.02 — Support multiple audiobook files and discs.
- [ ] P6.03 — Automatically recognize embedded chapters.
- [ ] P6.04 — Improve audiobook metadata extraction.
- [ ] P6.05 — Improve audiobook cover extraction.
- [ ] P6.06 — Display full, clearly visible artwork in the player.
- [ ] P6.07 — Improve playback controls and progress seeking.
- [ ] P6.08 — Implement reliable chapter skipping.
- [ ] P6.09 — Implement playback speed controls.
- [ ] P6.10 — Implement reliable sleep timers.
- [ ] P6.11 — Implement background audio playback.
- [ ] P6.12 — Implement lock-screen media controls.
- [ ] P6.13 — Handle calls, interruptions and headphone disconnections.
- [ ] P6.14 — Restore listening position after application restart.
- [ ] P6.15 — Improve audiobook bookmarks.
- [ ] P6.16 — Verify offline audiobook playback.
- [ ] P6.17 — Keep TTS inside the EPUB and PDF readers.
- [ ] P6.18 — Remove unnecessary standalone TTS screens.
- [ ] P6.19 — Improve TTS voice selection.
- [ ] P6.20 — Improve narration playback controls.
- [ ] P6.21 — Synchronize spoken text with reader highlighting.
- [ ] P6.22 — Automatically follow narrated text.
- [ ] P6.23 — Automatically turn pages during narration.
- [ ] P6.24 — Preserve narration position after interruptions.
- [ ] P6.25 — Integrate the existing Gemini API configuration securely.
- [ ] P6.26 — Identify speakers and characters in dialogue.
- [ ] P6.27 — Assign distinct character voices.
- [ ] P6.28 — Improve AI multi-voice narration continuity.
- [ ] P6.29 — Cache generated narration locally.
- [ ] P6.30 — Implement narration prefetching.
- [ ] P6.31 — Provide device TTS fallback when AI services fail.
- [ ] P6.32 — Improve AI narration highlighting accuracy.
- [ ] P6.33 — Align audiobook audio with corresponding EPUB text.
- [ ] P6.34 — Implement synchronized read-along mode.
- [ ] P6.35 — Implement seamless reading and listening mode switching.
- [ ] P6.36 — Prevent simultaneous conflicting audio sessions.

## P7 — Statistics, journal and voice recordings

- [ ] P7.01 — Remove fabricated statistics and placeholder activity.
- [ ] P7.02 — Calculate accurate pages read.
- [ ] P7.03 — Calculate accurate reading duration.
- [ ] P7.04 — Calculate accurate listening duration.
- [ ] P7.05 — Track chapters read and listened to.
- [ ] P7.06 — Track completed books accurately.
- [ ] P7.07 — Calculate reading streaks correctly.
- [ ] P7.08 — Distinguish current streak from longest streak.
- [ ] P7.09 — Implement accurate daily, weekly, monthly and yearly statistics.
- [ ] P7.10 — Fix reading activity calendar.
- [ ] P7.11 — Display correct activity for selected dates.
- [ ] P7.12 — Improve reading goals and challenges.
- [ ] P7.13 — Calculate estimated completion dates using real activity.
- [ ] P7.14 — Prevent duplicate reading and listening activity.
- [ ] P7.15 — Reconcile offline and cloud activity without losing sessions.
- [ ] P7.16 — Implement BrainPal-inspired statistical visualizations.
- [ ] P7.17 — Implement a dedicated per-book journal.
- [ ] P7.18 — Organize bookmarks, highlights, annotations and notes into tabs.
- [ ] P7.19 — Implement standalone voice recording.
- [ ] P7.20 — Implement book-specific voice recording.
- [ ] P7.21 — Implement speech-to-text transcription.
- [ ] P7.22 — Support transcript editing.
- [ ] P7.23 — Support recording playback and seeking.
- [ ] P7.24 — Support voice note renaming and deletion.
- [ ] P7.25 — Associate recordings with chapter and page timestamps.
- [ ] P7.26 — Generate AI summaries from completed-book notes and highlights.
- [ ] P7.27 — Import historical reading records after explicit approval.
- [ ] P7.28 — Preserve historical rereads without inventing exact reading dates.

## P8 — Native widgets and notifications

- [ ] P8.01 — Resolve iOS App Group shared storage limitations.
- [ ] P8.02 — Determine a working architecture compatible with free Apple signing.
- [ ] P8.03 — Verify signed application and widget entitlements.
- [ ] P8.04 — Ensure widgets use the correct signed-in account.
- [ ] P8.05 — Clear private widget data after logout.
- [ ] P8.06 — Refresh widgets when application data changes.
- [ ] P8.07 — Refresh widgets within operating-system scheduling limits.
- [ ] P8.08 — Implement graceful offline widget behaviour.
- [ ] P8.09 — Verify widget deep links open the installed native application.
- [ ] P8.10 — Currently reading widget.
- [ ] P8.11 — Now playing audiobook widget.
- [ ] P8.12 — Listening shelf widget.
- [ ] P8.13 — Reading streak widget.
- [ ] P8.14 — Today's reading activity widget.
- [ ] P8.15 — Reading goals widget.
- [ ] P8.16 — Reading calendar widget.
- [ ] P8.17 — Voice notes and transcript widget.
- [ ] P8.18 — Personal bookshelf widget.
- [ ] P8.19 — Reconcile the original 13-widget requirement with the nine current widget types.
- [ ] P8.20 — Verify all supported widget sizes.
- [ ] P8.21 — Verify Android widget compatibility.
- [ ] P8.22 — Implement notification permission handling.
- [ ] P8.23 — Implement reading reminders.
- [ ] P8.24 — Implement reading goal notifications.
- [ ] P8.25 — Implement streak reminders.
- [ ] P8.26 — Implement notification preferences.
- [ ] P8.27 — Prevent duplicate notifications.
- [ ] P8.28 — Verify notification deep links.
- [ ] P8.29 — Ensure notifications respect account changes.

## P9 — Backend, database, security and optimization

- [ ] P9.01 — Retain Railway as the central backend.
- [ ] P9.02 — Retain Neon PostgreSQL.
- [ ] P9.03 — Audit the existing 17-domain database architecture.
- [ ] P9.04 — Verify actual domain database routing.
- [ ] P9.05 — Maintain shared account and book identifiers.
- [ ] P9.06 — Verify cross-domain data integrity.
- [ ] P9.07 — Prevent large binary objects from consuming database storage.
- [ ] P9.08 — Monitor Neon project-wide storage usage.
- [ ] P9.09 — Implement safe activity aggregation.
- [ ] P9.10 — Implement safe retention and cleanup policies.
- [ ] P9.11 — Validate database indexes and query performance.
- [ ] P9.12 — Verify Flyway migrations V46 and V47.
- [ ] P9.13 — Prevent future migration checksum conflicts.
- [ ] P9.14 — Verify ownership checks on all API endpoints.
- [ ] P9.15 — Prevent cross-account data exposure.
- [ ] P9.16 — Protect local media and preferences from account leakage.
- [ ] P9.17 — Validate access token expiry and renewal.
- [ ] P9.18 — Secure API keys and environment variables.
- [ ] P9.19 — Validate request payloads and metadata size limits.
- [ ] P9.20 — Prevent unauthorized file and metadata access.
- [ ] P9.21 — Implement appropriate API rate limiting.
- [ ] P9.22 — Audit dependencies and security vulnerabilities.
- [ ] P9.23 — Optimize application startup time.
- [ ] P9.24 — Optimize large library loading.
- [ ] P9.25 — Reduce redundant API requests.
- [ ] P9.26 — Implement appropriate metadata caching.
- [ ] P9.27 — Optimize image and artwork loading.
- [ ] P9.28 — Optimize local file fingerprinting.
- [ ] P9.29 — Reduce background battery consumption.
- [ ] P9.30 — Implement reliable synchronization conflict resolution.
- [ ] P9.31 — Implement backend health monitoring and diagnostics.
- [ ] P9.32 — Maintain minimal infrastructure costs without additional paid storage.

## P10 — Comprehensive testing and final release

- [x] P10.01 — Audit all active repository branches.
- [x] P10.02 — Identify conflicting or reverted implementations.
- [ ] P10.03 — Consolidate approved implementations into main.
- [ ] P10.04 — Remove obsolete code and unused dependencies safely.
- [ ] P10.05 — Update architecture and feature documentation.
- [ ] P10.06 — Finalize onboarding after the remaining features are stable.
- [x] P10.07 — Resolve all Flutter analyzer errors.
- [x] P10.08 — Resolve actionable Flutter analyzer warnings.
- [x] P10.09 — Pass the complete Flutter unit test suite.
- [x] P10.10 — Pass the complete widget test suite.
- [x] P10.11 — Pass backend Maven tests.
- [ ] P10.12 — Pass database migration tests.
- [ ] P10.13 — Pass authentication integration tests.
- [ ] P10.14 — Pass offline synchronization tests.
- [ ] P10.15 — Pass duplicate import and file relinking tests.
- [ ] P10.16 — Pass account isolation and concurrency tests.
- [ ] P10.17 — Pass EPUB, PDF and audiobook integration tests.
- [x] P10.18 — Pass native widget contract tests.
- [ ] P10.19 — Test signup, login and logout on iPhone.
- [ ] P10.20 — Test EPUB and PDF imports on iPhone.
- [ ] P10.21 — Test large audiobook imports.
- [ ] P10.22 — Test application behaviour in airplane mode.
- [ ] P10.23 — Test synchronization after reconnecting.
- [ ] P10.24 — Test cross-device reading and listening progress.
- [ ] P10.25 — Test background playback and lock-screen controls.
- [ ] P10.26 — Test standard TTS and AI narration.
- [ ] P10.27 — Test every supported widget.
- [ ] P10.28 — Test bookshelf and figurine rendering.
- [ ] P10.29 — Test voice recording and transcription.
- [ ] P10.30 — Test backup and restoration.
- [ ] P10.31 — Test application updates without local media loss.
- [ ] P10.32 — Perform equivalent Android device testing.
- [ ] P10.33 — Validate production database migration readiness.
- [ ] P10.34 — Deploy the tested Railway backend.
- [ ] P10.35 — Verify production API functionality.
- [ ] P10.36 — Generate the final Android APK.
- [ ] P10.37 — Generate the final iOS IPA using Codemagic.
- [ ] P10.38 — Verify the IPA corresponds to the intended Git commit.
- [ ] P10.39 — Verify the IPA widget extension bundle.
- [ ] P10.40 — Sign and install the IPA using Sideloadly.
- [ ] P10.41 — Verify seven-day signing refresh without losing application data.
- [ ] P10.42 — Obtain final user acceptance.

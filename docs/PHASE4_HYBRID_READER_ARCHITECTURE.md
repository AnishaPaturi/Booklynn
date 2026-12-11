# Booklynn Phase 4 — Hybrid 3D Book Reader, Reading Experience & Journal

Branch: `feat/phase4-3d-reading-experience` (branched off `feat/phase3-3d-bookshelves-collections` @ `01d05db`)

## 1. Screen Classification & Shared Engine Reuse

Phase 4 implements Screens 25–29 on top of Phase 1's shared Three.js r159 + `flutter_inappwebview` runtime (`lib/core/rendering3d/`, `assets/3d/sanctuary_engine.js`), Phase 2/3's `VirtualBookSpec`, and a new `assets/3d/reading_scenes.js` (`21,359` bytes) module orchestrated by `lib/core/reading3d/`. Zero competing 3D engines or new `pubspec.yaml` dependencies were added.

| # | Screen | Route | Rendering Mode | Primary Implementation |
|---|---|---|---|---|
| 25 | Reading Hub | `/reading` | Native Flutter UI | `ReadingScreen` (no 3D loop) |
| 26 | Book Reader | `/reader/:bookId/:fileId` | Hybrid 3D + Native Flutter | `ReaderScreen` (`HybridReaderSceneController` + native EPUB/PDF/DOCX/TXT) |
| 27 | Read Aloud | `/read-aloud/:bookId` | Genuine Full 3D | `TtsScreen` (`ReadAloudSceneController` + `TtsTextDisplay` & `TtsControls`) |
| 28 | Journal | `/journal` | Genuine Full 3D | `JournalScreen` (`JournalDeskSceneController`) |
| 29 | New Journal Entry | `/journal/new` | Native Flutter UI | `NewJournalEntryScreen` (no 3D loop) |

---

## 2. Hybrid Reader Three-Layer Composition (`Screen 26`)

1. **Layer 1 — Genuine 3D Environment (`HybridReaderSceneController` + `reading_scenes.js`)**:
   - Procedural reading desk & leather/linen blotter, brass desk lamp, articulated physical book mesh matching the active `Book` artwork & dimensions, cover opening/closing hinge animation, and real-time vertex-deformed parabolic curved page-turning mesh (`makeCurvedTurningPage`).
   - **Section 21 Idle Power-Saving**: `animateLoop()` in `sanctuary_engine.js` suspends redundant WebGL draws (`supportsIdleSleep: true` / `isActiveMotion()`) once camera motion, cover hinge, and page-turn arcs settle (~1.3s), waking immediately on page flips, environment edits, drags, or Mode C book inspection.
   - Completely unmounted when `ReadingEnvironmentPreset.distractionFree` or `ReaderVisualMode.distractionFree` is selected or when `fullScreenMode` is active.
2. **Layer 2 — Crisp Native Document Surface (`BooklynnInsetReadingWell` + EPUB/PDF/DOCX/TXT)**:
   - Native `PdfReaderView`, `EpubReaderView`, and `DocxReaderView` remain authoritative for text layout, font selection, line/paragraph spacing, search, text selection handles, highlights, annotations, bookmarks, and screen-reader accessibility.
   - Pointer gestures during active reading bypass Layer 1 (`IgnorePointer`) so 3D scenes never consume selection or scroll gestures.
   - Switching into **Mode C (`ReaderVisualMode.bookInspection`)** collapses Layer 2 inside `Visibility(maintainState: true)` — keeping the exact reading position and document controller alive in memory while rotating/zooming the closed 3D book across X/Y/Z axes.
3. **Layer 3 — Authoritative Application State (`Riverpod` + Railway + Neon)**:
   - Reuses existing `readerDocumentProvider`, `readerPositionServiceProvider`, `readingProgressNotifierProvider`, `bookFileAnnotationsProvider`, `readerBookmarksProvider`, `activityTrackingServiceProvider`, and `IOSWidgetService` without creating a second reading progress counter or altering document typography inside WebGL lighting changes.

---

## 3. Environment, Audio, Storage & Journal Architecture

- **Reading Environment Manager (`lib/core/reading3d/reading_environment.dart`)**:
  - 5 presets (`cozyDesk`, `naturalDaylight`, `darkAcademia`, `minimalStudio`, `distractionFree`), 5 ambient lighting moods (`daylight`, `warmEvening`, `neutralStudio`, `lowLight`, `darkEnvironment`), intensity (`0.15..1.0`), `pageTurnAnimationEnabled`, and `JournalNotebookMaterial` (7 finishes).
  - Persisted per-account in compact JSON (`sanctuary_reading_environment_v1`, `< 260` bytes verified in unit tests) — zero production Neon schema changes required.
- **Audio & Narration Coordination (`Screen 27`)**:
  - `TtsScreen` subscribes `ReadAloudSceneController` strictly to authoritative `ttsProvider` state (`isSpeaking`, `progressPercentage`, `currentChapter`), keeping background audio, Smart Skip, voice selection, voice commands, and `AudioService` lifecycle untouched. When real amplitude streams are unavailable, rings visualize playback state cleanly without fabricating word-level audio waveforms.
- **Journal & Unsaved Draft Protection (`Screens 28 & 29`)**:
  - Audited Neon migrations (`V1`–`V34`) and confirmed no dedicated `journal` PostgreSQL table exists; preserved account-scoped `AccountPreferences` storage (`sanctuary_journal_entries`), added edit/tags/bookId fields (`journal_provider.dart`), added account-scoped temporary draft recovery (`sanctuary_journal_temp_draft_v1`, cleared automatically on save or discard), duplicate-submission locking, and `PopScope` unsaved-changes confirmation inside pure native `NewJournalEntryScreen`.

---

## 4. Compatibility Integration Summary

- **Phase 1**: Shared `SanctuaryViewport`, `ThreeJsWebViewBackend`, `SanctuaryAssetRegistry`, `RenderQualityConfig`, and `BooklynnPalette` light/dark design tokens reused directly (`assets/3d/three.min.js` `668,024` bytes, `sanctuary_engine.js` `38,758` bytes, `reading_scenes.js` `21,359` bytes).
- **Phase 2 & 3**: `VirtualBookSpec` non-duplicating book projection, Saved Highlights (`/highlights`), and Favorite Quotes (`/quotes`) preserved intact and accessible from Reading Hub & Reader. Deleting journal entries never removes books, highlights, or favorite quotes.
- **Reading Hub Fixes**: Eliminated legacy hardcoded `68%` progress fallback when `book.progress == 0` and replaced non-functional snackbar actions with explicit document-availability routing (`Continue Reading` vs `Attach EPUB / PDF`, `Read Aloud`, and `Listen Audiobook`).

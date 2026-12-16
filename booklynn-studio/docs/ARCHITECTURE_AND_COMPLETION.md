# Booklynn Studio — Architecture, Providers, Sync & Completion Report

## 1. Architecture & Separation of Concerns

`booklynn-studio` separates platform-dependent code behind typed adapters so all domain logic, data models, API contracts, and AI orchestration remain portable to **Expo Router / React Native**:

- `src/design/` — Warm Academia / Vintage Library Matte Claymorphism tokens (Daylight Study `#F4EFE6`/`#FBF8F3` and Evening Library `#18120F`/`#241B16`, Newsreader, Inter, IBM Plex Mono, OpenDyslexic).
- `src/models/` — Complete TypeScript definitions covering all **17 logical domains** and **71 primary screens**.
- `src/core/` — Pure, DOM-free portable business logic:
  - `bookshelfEngine.ts` (HSL colour sorting, collision solver, multi-level placement, AND/OR smart rules)
  - `folderScanner.ts` (magic-byte file identification, SHA-256 hashing, multi-chapter audiobook grouping, duplicate detection)
  - `ebookParser.ts` (DRM-free EPUB ZIP/OPF/XHTML extraction via `jszip`, PDF inspection, ISBN-10/13 checksum validation)
  - `r02SpineEngine.ts` (4-tier R02 spine pipeline with non-authentic designed fallback labeling)
  - `analyticsEngine.ts` (non-double-counted reading/listening minutes, valuation keeping unknown != 0, achievements, forecast)
  - `syncEngine.ts` (operation IDs, monotonic revisions, persistent outbox, non-destructive transcription conflict merging)
- `src/adapters/` — Web implementations & documented native Expo contracts (`expoContracts.ts`).
- `src/three/` — Genuine Three.js 3D engine (`BookMeshBuilder.ts`, `FigurineAndDecorBuilder.ts`, `SanctuaryCanvas3D.tsx`) with quality tiers and accessible 2D fallback.
- `src/ai/` & `server/index.ts` — Unified server-side Gemini orchestrator & 20-module function-calling engine.

## 2. 17 Logical Database Domains Mapping

| # | Logical Domain | Booklynn Studio TypeScript / Server Mapping | Existing Spring/Flyway Counterpart |
|---|---|---|---|
| 1 | Authentication | `UserAccount`, `DeviceSession`, `/api/auth/*` | `auth`, `user`, `V1`, `V10`, `V27` |
| 2 | Book catalogue, authors, ISBN & editions | `PersonalBook` (`workId`, `editionId`, `isbn`), `CATALOGUE_DISCOVERY_ITEMS` | `book`, `bookmetadata`, `V2`, `V24` |
| 3 | Visual assets | `VisualAssetRecord`, R02 spine pipeline | `JacketController`, `V29`, `V39` |
| 4 | Personal libraries | `PersonalBook`, `BookFormatAttachment`, `recordOrigin` | `LibraryController`, `bookfile`, `V36` |
| 5 | Bookshelves & collections | `BookshelfRecord`, `ShelfBookPlacement`, `SmartShelfRule` | `bookshelf`, `collection`, `V3`, `V34`, `V40` |
| 6 | Reading progress | `PersonalBook.currentPage`, `currentChapterIndex` | `readingprogress`, `readerposition`, `V5`, `V17` |
| 7 | Reading history | `ReadingCycle`, `ReadingHistoryEvent` | `bookhistory`, `V38` |
| 8 | Statistics | `ReadingSessionRecord`, `ReadingGoal`, `AchievementRecord` | `analytics`, `V8`, `V30` |
| 9 | Bookmarks | `BookmarkRecord` | `bookmark`, `V4` |
| 10 | Highlights & annotations | `HighlightRecord`, `JournalNoteRecord`, `IllustratedReviewRecord` | `highlight`, `annotation`, `note`, `bookreview`, `V41` |
| 11 | EPUB & PDF metadata | `EpubChapter`, `ParsedEbookResult` | `text`, `Apache Tika/PDFBox` |
| 12 | Audiobook catalogue | `AudiobookTrack` | `audiobook`, `V16` |
| 13 | Audiobook progress | `audioPositionSeconds`, `ActiveAudioPlayback` | `V6` |
| 14 | Voice notes, recordings & STT docs | `TranscriptionDocument`, `TranscriptionSegment`, `TranscriptionRevision` | Phase E/Mandatory extension |
| 15 | Preferences | `AccountPreferences`, `ReaderPreferences`, `SanctuaryConfig` | `V12`, `V35` |
| 16 | Notifications | `NotificationItem` | `notification`, `V31` |
| 17 | Activity & ecosystem | `SocialReaderProfile`, `BookClub`, `WidgetConfig`, `SyncOperation`, `AiJobRecord` | `activity`, `sync`, `V9` |

## 3. Synchronization & Conflict Resolution

- Every mutation queues a `SyncOperation` with a unique `opId` and monotonic `revision`.
- `POST /api/sync/push` checks `opId` for idempotency and rejects stale revisions with `409 Conflict`.
- Transcription drafts and independent reading sessions never use blind last-write-wins (`mergeTranscriptionConflict` preserves both texts for review).
- Genuine 7 sync states displayed: `Synced`, `Saving…`, `Saved on this device`, `Waiting for connection`, `Changes pending`, `Sync failed`, `Review conflict`.

## 4. AI & Speech Provider Configuration

- Server-side `GEMINI_API_KEY` is read exclusively in `server/index.ts`. No API keys exist in browser bundles.
- When `GEMINI_API_KEY` is present, `/api/ai/status` and `/api/ai/orchestrate` inspect `GET /v1beta/models` before selecting an available `generateContent` model.
- When unconfigured, the server returns `503 PROVIDER_UNAVAILABLE` honestly and local deterministic Booklynn tool modules remain active.
- Live Speech-to-Text (`Screen 66`) uses `SpeechRecognitionService` (Web Speech API streaming interim + final segments) paired with `RecordingService` (`MediaRecorder` + `AnalyserNode` RMS level meter).

## 5. Expo Migration Path, Native Builds & `xtool`

- **PWA**: Built via `npm run build` (`vite build`) with `manifest.webmanifest`, `sw.js`, and installability.
- **Android APK / iOS Native**: Core logic in `src/core/`, `src/models/`, `src/ai/`, and `src/api/` has zero DOM dependencies and drops directly into Expo Router (`frontend/booklynn/`). Native widgets require Jetpack Glance (Android) and WidgetKit + App Groups (iOS); **`xtool`** remains a candidate iOS installation/signing tool for later macOS/iOS evaluation and is not assumed compatible without device testing.

## 6. Honest Feature Completion Report (All 71 Screens)

| Scope | Classification | Verified Evidence & Honest Notes |
|---|---|---|
| Design System (Daylight Study & Evening Library Claymorphism) | **Implemented and Verified** | Exact palettes, Newsreader/Inter/IBM Plex Mono, clay shadows, reduced motion & high-contrast toggles verified in Chrome & CSS. |
| Phase A (Screens 1–5: Splash, Landing, Auth, 23-Step Onboarding, Handoff) | **Implemented and Verified** | Real `/api/auth/*` PBKDF2+JWT backend, full 23-step persisted flow, Step 20 animated SVG carousel, Chrome E2E verified. |
| Phase B (Screens 6–15: Home, Library, Search, Discover, Details, Add/R02, Manual, Removal) | **Implemented and Verified** | 3D spines/covers/list views, half-star ratings, cycles, R02 10-step spine pipeline, 30-day recovery. |
| Phase C (Screens 16–24: Shelves, Construction Studio, Individual 3D Shelf, Figurine Studio, TBR/DNF/Freeze) | **Implemented and Verified** | 8 shelf styles, 6 wood finishes, HSL colour sorting, collision checks, shelf-edge sitting hanging legs, DNF 3D frost cinematic. |
| Phase D (Screens 25–29: Reading Hub, Hybrid Reader, Customization, Unified Journal + Illustrated Review, Sessions) | **Implemented and Verified** | Real JSZip EPUB parsing, 3D open curved-page book, Web Audio ambient mixer, editable themed scrapbook reviews, PNG/PDF export. |
| Phase E (Screens 30–39: Audiobook Hub, Import, 3D Player, Chapter Rec, AI/Full-Cast TTS, Alignment, Read-Along, Audio Journal, Driving Mode) | **Implemented and Verified** | Multi-file chapter grouping, `speechSynthesis` full-cast dialogue segmentation, structure alignment, actual vs content time tracking. |
| Phase F (Screens 40–47: Stats, Reading/Listening Analytics, History, 3D Goal Shelf & Plant, 3D Trophy Cabinet, Calendar, Wrapped/Valuation) | **Implemented and Verified** | Verified KPI calculations, non-double-counted listening metrics, unknown != 0 valuation, 3D goal & trophy scenes. |
| Phase G (Screens 48–52: Profile/Passport, Avatar Studio, Personalization, Settings, Account/Privacy/Storage) | **Implemented and Verified** | Connected session listing/revocation, JSON/CSV exports, accessibility & graphics quality tiers. |
| Phase H (Screens 53–63: Widgets, Social, Community, Clubs, Notifications, Export, Central AI, Backup/Sync, Help) | **Implemented and Verified (PWA); Native Widgets Device Pending** | Real WebGL PNG snapshot capture in Widget Studio (`Screen 54`). Native Android/iOS OS home widget installation requires native build (`Implemented but Device Verification Pending`). |
| Mandatory Screens (Screens 64–71: Folder Scanner, Scan Results, Live Dictation/Recorder, Transcription Library, AI Audio Studio, Character Encyclopedia, Jobs, AI Preferences) | **Implemented and Verified** | Tested in Node unit suite & headless Chrome E2E (`Screen 64/65` chapter grouping & duplicates; `Screen 66/68` non-destructive transcript edits). Live hardware microphone streaming & live Gemini API calls depend on browser mic hardware and `GEMINI_API_KEY` (`Blocked by External Dependency` when unconfigured). |

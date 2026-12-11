# Booklynn — Phase F: Immersive 3D Statistics, Reading Analytics & Historical Data Reconciliation

## 1. Historical Data Audit & Root Causes Found

Tracing the full `Neon PostgreSQL -> Railway API -> Flutter Repository -> Riverpod Provider -> UI` pipeline uncovered the following defects:

1. **Backend <-> Flutter DTO Field Mismatches (Silent Zeroing)**:
   - `ActivitySummaryResponse` (`backend`) returned `activities: [{ date, readingMinutes, audiobookMinutes, ttsMinutes, pagesAdvanced, active }]`, whereas `DailyActivityResponse` (`frontend`) looked for `dailyBreakdown`, `pagesRead`, and flat summary fields — yielding empty charts and `0` minutes.
   - `BooksCompletedResponse` returned `monthlyBreakdown[].count`, while `books_completed.dart` read `booksCount`.
   - `GenreAnalyticsResponse` and `AuthorAnalyticsResponse` returned `genres` / `authors` with `booksCompleted`, while Flutter expected `topGenres` / `bookCount` and `topAuthors` / `completedCount`.
   - `ReadingPaceResponse` returned `pagesPerDay`, `minutesPerDay`, `activeDaysCount`, `totalPagesAdvanced`, `totalReadingMinutes`, while Flutter looked for `averagePagesPerDay`, `averageMinutesPerDay`, `averageMinutesPerSession`, `totalSessions`.
   - `ListeningAnalyticsResponse` returned nested `{ audiobook: { totalMinutes, sessions }, tts: { totalMinutes, sessions }, combinedListeningMinutes }`, while Flutter parsed flat keys (`audiobookMinutes`, `ttsMinutes`, etc.).
   - `AnalyticsOverviewResponse.fromJson` conflated `pagesAdvanced` with `activeReadingDays` and fell back `booksCompletedThisYear` to lifetime `completedBooks`.

2. **Historical Books Missing from Yearly History / Overview**:
   - `BookRepository.findCompletedBooksBetween`, `countCompletedBooksBetween`, `countCompletedBooksByGenre`, and `countCompletedBooksByAuthor` filter on `completedAt BETWEEN start AND end`. Completed imported records (including bulk historical imports where `completedAt` is null or in earlier years, and completed books later reopened for rereading in `ActivitySessionService` with completions stored in `book_reading_history`) were dropped when querying the default current year.
   - `AnalyticsService.getOverview` counted `DELETED` books in `totalBooks` (`countByCreatedBy_Id`).
   - `ReadingCalendarService` queried `book.getPublisher()` instead of `book.getEditionAuthor()`, scanned all lifetime sessions per month request instead of the month window, and did not split cross-midnight sessions or include historical `Book.completedAt` entries.
   - `AnalyticsService`, `ReadingStreakService`, `ReadingCalendarService`, and `ReadingWrapUpService` only read V8 `reading_activity_sessions`, missing V30 (`daily_activity_summary`) and V16 (`audiobook_listening_sessions`) records.

3. **Streak & Widget Consistency Defects**:
   - `ReadingStreakService.calculateStreaks` documented active days as `>= 5 minutes OR >= 1 page advanced` but only checked `>= 300 seconds`.
   - On Android, `HttpAnalyticsRepository.getStreaks` returned local widget check-ins without merging remote server streaks/freezes, and Android `MainActivity` lacked a `syncStreak` handler to update `ReadingStreakWidgetProvider`.
   - `ReadingCalendarScreen` rendered day 1 under Monday without weekday offset padding, drew hardcoded modulo coral beads (`d % 7 == 0 || d == 22`), and rendered a hardcoded fallback for Nov 24 (`45 pages / 52 min / 2 books`) whenever no day was selected.

---

## 2. Verification & Architecture Implemented

- **Backend Repairs (`backend/reading-sanctuary-api`)**:
  - Added `ActivityReconciliationSupport` for proportional cross-midnight splitting across user-local `ZoneId`, non-double-counting merge of V8, V30, and V16 sessions, and `Book.getEditionAuthor()` resolution.
  - Fixed `AnalyticsService`, `ReadingStreakService`, `ReadingCalendarService`, `ReadingWrapUpService`, `AnalyticsController`, `BookRepository`, and `BookReadingHistoryRepository` (preserving all existing Spring injection contracts & backwards-compatible constructors).

- **Authoritative Client Reconciliation (`frontend/reading_sanctuary_app`)**:
  - Repaired all 7 analytics Flutter models (`analytics_overview.dart`, `daily_activity.dart`, `books_completed.dart`, `genre_analytics.dart`, `author_analytics.dart`, `reading_pace.dart`, `listening_analytics.dart`) to deserialize both canonical Spring Boot DTO keys and legacy keys accurately.
  - Added `AuthoritativeAnalyticsService` + updated `analytics_providers.dart` with `historicalReconciliationProvider` to account for active, dated, undated historical (`no completion date` — never fabricated!), reread, TBR, and DNF records across 0–1,000+ books, plus `safePercentDelta` preventing `Infinity%`.
  - Fixed Android & iOS streak parity (`syncStreak` added to `ReadingStreakWidgetProvider.kt` and `MainActivity.kt`; `HttpAnalyticsRepository.getStreaks` merges local + remote check-ins & freezes on both platforms).

- **Shared Genuine Full 3D Rendering (`assets/3d/analytics_scenes.js`, `lib/core/analytics3d/`)**:
  - Extended `SanctuarySceneId` (`analyticsMuseum`, `goalsGallery`, `yearlyWrapUp`, `calendarSculpture`, `activityObservatory`, `dailyClock`, `weeklyTowers`, `annualHeatmap`).
  - Added `Analytics3DStage` & `Analytics3DSceneController` supporting raycast object picking, front orthographic comparison mode (`setOrthoInspection`) to eliminate 3D perspective height distortion, accessible data tables, camera reset, and native fallbacks.
  - Upgraded all 8 screens (`40..47`):
    - `/statistics` & `/analytics` (`AnalyticsDashboardScreen`) — 3D Reading Museum
    - `/statistics/goals` (`ReadingGoalsScreen`) — 3D Goal Achievement Gallery
    - `/statistics/wrap-up` (`YearlyWrapUpScreen`) — 12-Scene 3D Exhibition & Year-to-Date Wrap-Up
    - `/calendar` (`ReadingCalendarScreen`) — 3D Physical Calendar Sculpture + weekday-aligned grid
    - `/reading-activity` (`Observatory`), `/reading-activity/daily` (`3D 24-Hour Clock`), `/reading-activity/weekly` (`3D Weekly Towers`), `/reading-activity/calendar` (`3D 365/366-Day Annual Heatmap Terrain`)

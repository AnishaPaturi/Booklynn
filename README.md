<p align="center">
  <img src="frontend/reading_sanctuary_app/assets/images/booklynn_logo.png" alt="Booklynn Logo" width="120" />
</p>

<h1 align="center">Booklynn</h1>

<p align="center">
  <strong>Every story, one home.</strong><br/>
  A cross-platform personal reading, audiobook, annotation, and habit-tracking ecosystem.
</p>

<p align="center">
  <a href="https://github.com/AnishaPaturi/reading-app/actions/workflows/backend-ci.yml">
    <img src="https://github.com/AnishaPaturi/reading-app/actions/workflows/backend-ci.yml/badge.svg" alt="Backend CI" />
  </a>
  <a href="https://github.com/AnishaPaturi/reading-app/actions/workflows/frontend-ci.yml">
    <img src="https://github.com/AnishaPaturi/reading-app/actions/workflows/frontend-ci.yml/badge.svg" alt="Frontend CI" />
  </a>
  <img src="https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white" alt="Flutter" />
  <img src="https://img.shields.io/badge/Java-25-ED8B00?logo=openjdk&logoColor=white" alt="Java 25" />
  <img src="https://img.shields.io/badge/Spring_Boot-4.1-6DB33F?logo=springboot&logoColor=white" alt="Spring Boot" />
  <img src="https://img.shields.io/badge/PostgreSQL-18-4169E1?logo=postgresql&logoColor=white" alt="PostgreSQL 18" />
</p>

<p align="center">
  <a href="#2-project-overview">Overview</a> ·
  <a href="#4-key-features">Features</a> ·
  <a href="#7-system-architecture">Architecture</a> ·
  <a href="#9-installation-and-setup">Setup</a> ·
  <a href="#11-api-documentation">API</a> ·
  <a href="#13-testing-and-quality-assurance">Testing</a> ·
  <a href="#15-deployment">Deployment</a>
</p>

---

## 1. Table of Contents

- [2. Project Overview](#2-project-overview)
- [3. Problem Statement](#3-problem-statement)
- [4. Key Features](#4-key-features)
- [5. Screenshots & Visual Preview](#5-screenshots--visual-preview)
- [6. Technology Stack](#6-technology-stack)
- [7. System Architecture](#7-system-architecture)
- [8. Project Directory Structure](#8-project-directory-structure)
- [9. Installation and Setup](#9-installation-and-setup)
- [10. Environment Variables and Configuration](#10-environment-variables-and-configuration)
- [11. API Documentation](#11-api-documentation)
- [12. Usage Instructions](#12-usage-instructions)
- [13. Testing and Quality Assurance](#13-testing-and-quality-assurance)
- [14. Security Considerations](#14-security-considerations)
- [15. Deployment](#15-deployment)
- [16. Roadmap and Future Enhancements](#16-roadmap-and-future-enhancements)
- [17. Contributing Guidelines](#17-contributing-guidelines)
- [18. License](#18-license)
- [19. Author, Contact & Documentation Library](#19-author-contact--documentation-library)

---

## 2. Project Overview

**Booklynn** unifies a reader's entire digital library into one private, customizable, multi-platform space. Instead of scattering books, audio files, highlights, reading logs, and shelf organization across disconnected apps, Booklynn brings them together under a single account and data model.

- **What it does:** Combines a multi-format ebook reader (`EPUB`, `PDF`, `DOCX`, `TXT`), a full audiobook player (`MP3`, `M4B`, `M4A`, `OGG`, `OGA`, `OPUS`), device and neural-ready Text-to-Speech (`TTS`) narration, visual bookshelves (Covers and 3D Spines with automatic Smart Shelves), reading analytics with a monthly calendar and streak freezes, and offline-first multi-device synchronization.
- **Who it is for:** Avid readers, students, and listeners who own DRM-free ebooks and audiobooks across devices and want full ownership over their reading history, annotations, and library organization.
- **Main objective:** Deliver a cohesive, privacy-preserving reading sanctuary across **Android, Web, Windows Desktop, and iOS** backed by a modular **Spring Boot** API and **PostgreSQL** schema.

---

## 3. Problem Statement

Readers routinely struggle with fragmented workflows:

1. **Tool fragmentation:** Ebook readers, audiobook players, note apps, and reading trackers operate in silos with incompatible progress formats.
2. **Duplicate library entries:** Holding the same title as an `EPUB`, `PDF`, and `MP3` often creates three separate book records instead of one unified book with multiple attached files.
3. **Destructive or shallow tracking:** Marking a book **Did Not Finish (DNF)** or archiving it often erases reading sessions, progress snapshots, and annotations.
4. **Vendor lock-in and privacy:** Proprietary cloud ecosystems obscure user files, restrict export/offline access, and limit metadata customization (tropes, mood, spice, acquisition details, personal ratings).

**How Booklynn solves this:** Booklynn separates `Book` metadata from `BookFile` attachments, tracks per-file positions (`EPUB CFI`, PDF page, scroll anchor, audio timestamp), reconciles files with SHA-256 checksums, isolates every query by authenticated user ID, and synchronizes changes incrementally via monotonic sync cursors and an offline client outbox.

---

## 4. Key Features

### Feature Summary by Category

| Category | Capabilities |
|---|---|
| **Core Ebook Reader** | Multi-format reading (`EPUB`, `PDF`, `DOCX`, `TXT`), claymorphic reader card & ToC/Bookmarks drawer, in-book search, 7 color themes (default Twilight plum, Day, Night, Night Contrast, Sepia, Sepia Contrast, Console), customizable fonts (`.ttf`/`.otf` import), margins, writing systems (`LTR`, `RTL`, CJK vertical), and touch/volume-key page flipping. |
| **Audiobook System** | DRM-free `M4B`, `MP3`, `M4A`, `OGG`, `OGA`, `OPUS` playback via `just_audio` + `audio_service`; ID3 metadata & cover extraction (`audio_metadata_reader`); multi-track chapter grouping; variable speed & `-15s`/`+30s` skip; sleep timer (`15–60 min`, end of chapter/track, fade-out, shake-to-extend); timestamped bookmarks; dynamic palette colors; Android home-screen widgets; Web IndexedDB audio storage. |
| **TTS & Reading Assistant** | On-device TTS (`flutter_tts`), Piper voiceover studio / narration utilities, document text extraction (`Apache Tika` + `PDFBox`), dictionary lookup & hybrid translation, and AI reading/document workspace integrations. |
| **Annotations & Journal** | Color-coded highlights (solid, underline, wavy), anchored chapter/page notes, saved quotes collection, reading bookmarks, book reviews, and a dedicated Reading Journal. |
| **Library, Discovery & Bookshelves** | Unified `Book` + `BookFile` model; platform-aware folder scanning (`DiscoverBooksScreen` using Android SAF, desktop directory traversal, Web file picker) with SHA-256 duplicate checks; Covers & 3D Spines shelf views; 14 automatic **Smart Shelf** categories; per-book resize mode (`S`/`M`/`L` + continuous slider); DNF flow & recoverable **Forgotten Shelf (Trash)**. |
| **Analytics & Habit Tracking** | Monthly **Reading Calendar** (read days, missed days, daily drill-down), 7-day reading momentum, current & best daily streaks, streak freezes, reading pace & estimated days remaining, yearly wrap-up, and genre breakdown charts. |
| **Authentication & Sync** | Email/password registration & login, Google OAuth 2.0 Sign-In, guest/local exploration mode, stateless JWT Bearer auth, monotonic cursor delta sync (`/api/v1/sync`), local outbox persistence, and 25-language localization (`lib/l10n`). |

### Implementation Status & Known Limitations

- **Implemented:** Full backend REST API (31 controllers across 24 domain packages), PostgreSQL schema with 26 Flyway migrations (`V1`–`V26`), Flutter multi-format reader (`EPUB`, `PDF`, `DOCX`, `TXT`), audiobook player, annotations, smart shelves, analytics & calendar, offline download manager, and 25-locale UI strings.
- **Tracked Limitations / In Progress:**
  - **Spine Scanner (`ScanSpinesSheet`):** Currently demonstrates a simulated spine-detection workflow; live device camera OCR is planned.
  - **Android Release Media Notifications:** Release APK builds require a valid custom-action icon resource and `POST_NOTIFICATIONS` permission alignment for `AudioService` lock-screen controls.
  - **Web Audiobook Import:** `AudiobookImportService` relies on `dart:io` file APIs for local folder scanning; browser file-picker/IndexedDB parity is tracked for improvement.
  - **Concurrent Initial Progress PUTs:** Rapid simultaneous initial progress saves can race on the unique user-file progress constraint and are handled with retry/debounce hardening.

> Detailed feature specifications live in [`Features.md`](Features.md), [`BOOK.md`](BOOK.md), [`AUDIO.md`](AUDIO.md), and [`TTS.md`](TTS.md).

---

## 5. Screenshots & Visual Preview

| Onboarding & Value Prop | Feature Cards | Profile & Bookshelf Hub |
| :---: | :---: | :---: |
| <img src="frontend/reading_sanctuary_app/assets/images/landing/landing_slide_1.png" alt="Booklynn Onboarding Slide 1" width="240" /> | <img src="frontend/reading_sanctuary_app/assets/images/landing/landing_slide_2.png" alt="Booklynn Onboarding Slide 2" width="240" /> | <img src="profile_screen.png" alt="Profile and Bookshelf Overview" width="280" /> |

---

## 6. Technology Stack

| Layer | Technology | Responsibility |
|---|---|---|
| **Frontend UI & State** | Flutter (Dart `>=3.3.0`), Riverpod, GoRouter | Cross-platform responsive UI (Android, Web, Windows, iOS), declarative routing with session restoration, and reactive state management across 28 feature modules. |
| **Reader & Media Engines** | `flutter_epub_viewer`, `pdfrx`, `docx_viewer`, `just_audio`, `audio_service`, `flutter_tts` | Rendering `EPUB`, `PDF`, `DOCX`, and `TXT` files; background audiobook playback; ID3 metadata parsing; and device Text-to-Speech narration. |
| **Local Storage & Offline** | `shared_preferences`, IndexedDB (Web), Android SAF | Caching preferences, sync cursors, client mutation outbox, and offline media blobs. |
| **Backend API** | Java 25, Spring Boot 4.1, Spring Security, Spring Data JPA | Modular monolith exposing versioned `/api/v1/` REST endpoints, stateless JWT validation, multipart streaming, and per-user authorization checks. |
| **Document Processing** | Apache Tika 2.9, Apache PDFBox 3.0, JAudioTagger 3.0 | Server-side text extraction, PDF page/metadata inspection, and audio tag parsing. |
| **Database & Migrations** | PostgreSQL 18, Flyway (`V1`–`V26`) | Relational persistence with strict schema versioning and H2 compatibility for isolated backend unit/slice tests. |
| **Object Storage** | Local Disk (`LocalStorageService`) & AWS SDK S3 2.29 (`S3StorageService`) | Storing uploaded ebooks, audiobooks, and custom covers locally in dev or via private S3 presigned URLs in production. |
| **CI/CD & Infrastructure** | GitHub Actions, Docker, Amazon ECR, Amazon ECS Fargate, S3 + CloudFront | Automated testing/analysis on push/PR and containerized backend + static Web deployment. |

---

## 7. System Architecture

```mermaid
flowchart TB
    subgraph Clients["Client Applications (Flutter)"]
        Web["Flutter Web\n(IndexedDB Audio + WebView EPUB)"]
        Android["Flutter Android\n(SAF + AudioService + Home Widgets)"]
        Desktop["Flutter Windows / iOS\n(Local Filesystem + Native Fonts)"]
    end

    subgraph Security["API Gateway & Security"]
        SpringSec["Spring Security 6\nStateless JWT + Google OAuth2 Verification"]
    end

    subgraph Backend["Spring Boot 4.1 Modular Monolith (/api/v1/)"]
        AuthUser["Auth & User\n(auth, user)"]
        Library["Books & Shelves\n(book, bookfile, bookmetadata, bookshelf, collection)"]
        ReaderAudio["Reader, Annotations & Audio\n(readingprogress, readerposition, annotation, bookmark, highlight, note, audiobook, tts)"]
        AnalyticsSync["Analytics & Sync\n(analytics, activity sessions, goals, sync, storage)"]
    end

    subgraph Data["Persistence & Object Storage"]
        PG[("PostgreSQL 18\nFlyway V1 - V26")]
        Storage[("Local Disk Storage\nor AWS S3 Presigned")]
    end

    Web -->|"HTTPS / REST + Bearer JWT"| SpringSec
    Android -->|"HTTPS / REST + Bearer JWT"| SpringSec
    Desktop -->|"HTTPS / REST + Bearer JWT"| SpringSec
    SpringSec --> AuthUser
    SpringSec --> Library
    SpringSec --> ReaderAudio
    SpringSec --> AnalyticsSync
    AuthUser --> PG
    Library --> PG
    ReaderAudio --> PG
    AnalyticsSync --> PG
    Library --> Storage
    ReaderAudio --> Storage
```

### Data & Sync Flow
1. **Authentication:** Clients sign up or log in via email/password or Google ID token (`/api/v1/auth/login`, `/api/v1/auth/google`), receiving a signed HMAC JWT validated statelessly on every protected request.
2. **Book & File Separation:** Creating or uploading a book associates one or more `BookFile` records (`EPUB`, `PDF`, `DOCX`, `TXT`, `MP3`, `M4B`, `M4A`, etc.) with SHA-256 checksums for duplicate detection and integrity verification.
3. **Reader & Playback Persistence:** Progress updates (`EPUB CFI`, PDF page, scroll offset, TTS position, audio milliseconds) debounce locally and persist to `/api/v1/reading-progress` and `/api/v1/books/{bookId}/files/{fileId}/reading-position`.
4. **Offline-First Sync:** Mutations queue locally when offline and reconcile via `/api/v1/sync` using per-device monotonic sequence cursors (`V9`).

### Database Schema Evolution
PostgreSQL schema changes are strictly managed in [`backend/reading-sanctuary-api/src/main/resources/db/migration/`](backend/reading-sanctuary-api/src/main/resources/db/migration/) across **26 Flyway migrations (`V1`–`V26`)**, covering users & Google OAuth (`V1`, `V10`, `V11`), books, metadata, series & trash (`V2`, `V13`, `V14`, `V20`, `V21`, `V22`, `V24`, `V26`), bookshelves & custom sizing (`V3`, `V12`), annotations, highlights, notes & quotes (`V4`, `V18`, `V19`), reading/TTS/audio progress (`V5`–`V7`, `V15`–`V17`, `V25`), analytics & streak freezes (`V8`), account storage cleanup (`V23`), and sync outbox logs (`V9`). See [`docs/architecture/DATABASE_SCHEMA.md`](docs/architecture/DATABASE_SCHEMA.md).

---

## 8. Project Directory Structure

```text
reading-app/
├── .github/workflows/                   # CI/CD pipelines (backend-ci, frontend-ci, production-deploy)
├── backend/reading-sanctuary-api/       # Java 25 / Spring Boot modular monolith
│   ├── src/main/java/com/readingsanctuary/api/
│   │   ├── analytics/                   # Activity sessions, streaks, goals, calendar analytics
│   │   ├── annotation/                  # Unified annotations, highlights, notes, bookmarks
│   │   ├── audiobook/                   # Audiobook tracks, bookmarks, playback & listening history
│   │   ├── auth/ & user/                # JWT auth, Google OAuth verification, user accounts
│   │   ├── book/ & bookfile/            # Book CRUD, multipart uploads, checksum deduplication
│   │   ├── bookmetadata/ & bookshelf/   # Rich metadata, covers, shelves, collections
│   │   ├── readerposition/ & readingprogress/ # Multi-format position & progress sync
│   │   ├── storage/ & sync/             # Local/S3 file delivery & cursor-based delta sync
│   │   └── text/ & tts/                 # Tika/PDFBox text extraction & TTS positions
│   ├── src/main/resources/db/migration/ # Flyway SQL migrations (V1 through V26)
│   ├── src/test/java/                   # 31 JUnit 5 / MockMvc test suites
│   ├── Dockerfile                       # Multi-stage JDK 25 build -> JRE 25 non-root runtime
│   └── pom.xml
├── frontend/reading_sanctuary_app/      # Flutter cross-platform application
│   ├── android/                         # Kotlin MainActivity, SAF handler, SpeechService, Home Widgets
│   ├── ios/ windows/ macos/ web/        # Platform runners & web manifest
│   ├── browser_extension/               # Companion browser reader extension
│   ├── lib/
│   │   ├── app/                         # MaterialApp.router, GoRouter guards, AppTheme
│   │   ├── core/                        # ApiClient, SyncEngine, ClayComponents, shared helpers
│   │   ├── l10n/                        # 25 language ARB files & generated localizations
│   │   ├── shared/                      # Shared Book models, repositories & Riverpod providers
│   │   └── features/                    # 28 modular feature packages (reader, audiobook, bookshelf, etc.)
│   ├── test/                            # 79 Flutter unit & widget test files
│   ├── config.json.example              # Google Sign-In configuration template
│   └── pubspec.yaml
├── docs/                                # Architecture, API, setup, testing & deployment guides
├── Features.md · BOOK.md · AUDIO.md · TTS.md
└── README.md
```

---

## 9. Installation and Setup

### Prerequisites
- **Java 25** (JDK 25) and Maven (or the bundled `./mvnw` / `.\mvnw.cmd` wrapper)
- **PostgreSQL 18** (running locally on port `5432`)
- **Flutter SDK (`>=3.3.0`)** & Dart SDK
- **Optional Platform Tooling:** Android Studio / Android SDK (for Android), Chrome (for Web), Windows Developer Mode enabled (for Windows Desktop plugin symlinks)

### 9.1 Clone the Repository

```bash
git clone https://github.com/AnishaPaturi/reading-app.git
cd reading-app
```

### 9.2 Database & Backend Setup

1. Create the PostgreSQL database:
   ```sql
   CREATE DATABASE reading_sanctuary_db;
   ```
2. Configure `backend/reading-sanctuary-api/.env` (or export environment variables — see [Section 10](#10-environment-variables-and-configuration)).
3. Start the Spring Boot backend (Flyway runs `V1`–`V26` automatically on startup):

   **Windows (PowerShell):**
   ```powershell
   cd backend\reading-sanctuary-api
   .\mvnw.cmd clean spring-boot:run
   ```

   **macOS / Linux:**
   ```bash
   cd backend/reading-sanctuary-api
   chmod +x mvnw
   ./mvnw clean spring-boot:run
   ```

4. Verify the backend is healthy:
   ```bash
   curl http://localhost:8080/actuator/health
   ```

### 9.3 Frontend Setup (Flutter)

1. Create `frontend/reading_sanctuary_app/.env` with your OAuth / API variables (see [Section 10](#10-environment-variables-and-configuration)) and optionally copy `config.json.example` to `config.json`.
2. Install packages and run on your target platform:

```bash
cd frontend/reading_sanctuary_app
flutter pub get

# Web (recommended port 3000 for OAuth origins)
flutter run -d chrome --web-port 3000

# Android Emulator (auto-routes to http://10.0.2.2:8080/api/v1)
flutter run

# Windows Desktop
flutter run -d windows
```

### Troubleshooting
- **Windows symlink error during `flutter run` / `flutter build`:** Enable **Developer Mode** in Windows Settings (`Privacy & security -> For developers`).
- **Stale incremental Java classes (`NoClassDefFoundError` / `$1` inner classes):** Always run `.\mvnw.cmd clean spring-boot:run` rather than incremental `spring-boot:run` after refactoring classes.
- **Google Sign-In fails locally:** Ensure `GOOGLE_WEB_CLIENT_ID` (Web) and Android debug/release SHA-1 fingerprints in Google Cloud Console match `GOOGLE_CLIENT_ID` on the backend.

---

## 10. Environment Variables and Configuration

> **Never commit `.env` files, keystores, or real secrets to version control.**

### Backend (`backend/reading-sanctuary-api/.env` or OS Environment)

| Variable | Required | Default / Example | Description |
|---|---|---|---|
| `DATABASE_URL` | Yes | `jdbc:postgresql://localhost:5432/reading_sanctuary_db` | PostgreSQL JDBC connection URL. |
| `DATABASE_USERNAME` | Yes | `postgres` | PostgreSQL username. |
| `DB_PASSWORD` | Yes | `your_db_password` | PostgreSQL password (also falls back to `DATABASE_PASSWORD`). |
| `READING_SANCTUARY_JWT_SECRET` | Yes | `base64_256_bit_secret_key` | HMAC secret used by `JwtConfig` to sign and verify access tokens. |
| `GOOGLE_CLIENT_ID` | For Google Auth | `your-web-client-id.apps.googleusercontent.com` | Google OAuth 2.0 Web Client ID used for token audience validation. |
| `SPRING_PROFILES_ACTIVE` | Prod only | `prod` | Enables `application-prod.properties` (AWS S3 storage & production settings). |
| `AWS_REGION` / `AWS_S3_BUCKET` | Prod only | `us-east-1` / `your-s3-bucket` | S3 bucket configuration for cloud book & cover storage. |

### Frontend (`frontend/reading_sanctuary_app/.env` & `--dart-define`)

| Variable / Flag | Required | Example | Description |
|---|---|---|---|
| `GOOGLE_WEB_CLIENT_ID` | For Google Auth | `your-web-client-id.apps.googleusercontent.com` | Web OAuth client ID loaded via `flutter_dotenv`. |
| `GOOGLE_SERVER_CLIENT_ID` | For Google Auth | `your-web-client-id.apps.googleusercontent.com` | Server client ID for Android ID-token exchange (also configurable in `config.json` from [`config.json.example`](frontend/reading_sanctuary_app/config.json.example)). |
| `API_BASE_URL` | Optional | `http://localhost:8080` or `https://api.yourdomain.com` | Passed via `.env` or `--dart-define=API_BASE_URL=...`; auto-defaults per platform in local dev. |

See [`docs/deployment/ENVIRONMENT_VARIABLES.md`](docs/deployment/ENVIRONMENT_VARIABLES.md) for CI/CD secrets (`AWS_DEPLOY_ROLE_ARN`, `CLOUDFRONT_DISTRIBUTION_ID`, `S3_WEB_BUCKET`).

---

## 11. API Documentation

All endpoints under `/api/v1/` require a valid `Authorization: Bearer <token>` header unless explicitly permitted in [`SecurityConfig.java`](backend/reading-sanctuary-api/src/main/java/com/readingsanctuary/api/config/SecurityConfig.java) (`/api/v1/users/register`, `/api/v1/auth/login`, `/api/v1/auth/google`, `/actuator/health`).

| Method(s) | Endpoint Base | Controller | Purpose |
|---|---|---|---|
| `POST` | `/api/v1/users/register`, `/api/v1/auth/login`, `/api/v1/auth/google` | `UserController`, `AuthController` | Account registration, email/password login, Google ID-token sign-in |
| `GET`, `PUT`, `DELETE` | `/api/v1/users/me` | `UserController` | Profile retrieval, updates, and cascading account/storage deletion |
| `GET`, `POST`, `PUT`, `DELETE` | `/api/v1/books`, `/api/v1/books/upload` | `BookController`, `BookUploadController` | Library listing, book CRUD, multipart upload, SHA-256 duplicate checks |
| `GET`, `PUT`, `POST` | `/api/v1/books/{bookId}/metadata`, `/api/v1/books/{bookId}/cover` | `BookMetadataController`, `BookCoverController` | Extended metadata (tropes, mood, spice, ISBN, price) & cover images |
| `GET`, `POST`, `DELETE` | `/api/v1/books/{bookId}/files`, `/api/v1/storage/*` | `BookFileController`, `CloudStorageController` | Multi-format file attachments & local/S3 presigned downloads |
| `GET`, `PUT` | `/api/v1/reading-progress/*`, `/api/v1/books/{bookId}/files/{fileId}/reading-position` | `ReadingProgressController`, `BookReadingPositionController` | Ebook reading progress (`EPUB CFI`, PDF page, percentage) |
| `GET`, `POST`, `DELETE` | `/api/v1/annotations`, `/api/v1/books/{bookId}/bookmarks`, `/highlights`, `/notes` | `AnnotationController`, `BookmarkController`, `HighlightController`, `BookNoteController` | Highlights, quotes, anchored notes, and bookmarks |
| `GET`, `POST`, `PUT`, `DELETE` | `/api/v1/shelves`, `/api/v1/collections` | `BookshelfController`, `CollectionController` | Custom shelves, shelf customization, and collections |
| `GET`, `POST`, `PUT` | `/api/v1/audiobooks`, `/api/v1/audiobooks/{id}/progress`, `/api/v1/books/{bookId}/files/{fileId}/tts-position` | `AudiobookController`, `AudiobookProgressController`, `TtsPlaybackController` | Audiobook tracks/progress/bookmarks & TTS narration positions |
| `GET`, `POST` | `/api/v1/analytics/*`, `/api/v1/goals`, `/api/v1/activity-sessions`, `/api/v1/sync/*` | `AnalyticsController`, `ReadingGoalController`, `ActivitySessionController`, `SyncController` | Reading calendar, streaks, goals, session heartbeats & delta sync |

Full request/response specifications are documented in [`docs/API_SPECIFICATION.md`](docs/API_SPECIFICATION.md) and [`docs/architecture/API_ARCHITECTURE.md`](docs/architecture/API_ARCHITECTURE.md).

---

## 12. Usage Instructions

1. **Create an Account or Continue as Guest:** Launch Booklynn, step through onboarding, and sign in with email/password, Google Sign-In, or guest mode for local exploration.
2. **Add or Discover Books:** Use **Add Book** to upload `EPUB`, `PDF`, `DOCX`, `TXT`, or audio files, or open **Discover Books** to scan local folders (Android SAF / Desktop / Web) with automatic duplicate detection.
3. **Read & Annotate:** Open any ebook to read inside the customizable claymorphic reader—switch color themes, import `.ttf`/`.otf` fonts, search text, jump via the **Contents / Bookmarks** drawer, or select passages to highlight, save quotes, look up definitions, or translate.
4. **Listen with Audiobooks or TTS:** Play DRM-free audiobooks with chapter navigation, speed control, and a sleep timer, or launch Text-to-Speech directly from the reader toolbar.
5. **Organize & Track Habits:** Switch between **Covers** and **3D Spines** on **My Bookshelf**, resize books individually, browse **Smart Shelves**, and review streaks and daily logs on the **Reading Calendar** and **Analytics** screens.

---

## 13. Testing and Quality Assurance

Automated tests exist across both the Spring Boot backend (`31` test suites using JUnit 5, Mockito, MockMvc, and H2) and the Flutter frontend (`79` unit and widget test files), executed automatically in GitHub Actions ([`backend-ci.yml`](.github/workflows/backend-ci.yml), [`frontend-ci.yml`](.github/workflows/frontend-ci.yml)).

### Run Backend Tests
```bash
cd backend/reading-sanctuary-api
./mvnw -B test        # Windows: .\mvnw.cmd -B test
```

### Run Frontend Analysis & Tests
```bash
cd frontend/reading_sanctuary_app
flutter analyze
flutter test
```

See [`docs/testing/TEST_STRATEGY.md`](docs/testing/TEST_STRATEGY.md) and [`docs/testing/API_TESTING.md`](docs/testing/API_TESTING.md) for testing details.

---

## 14. Security Considerations

- **Stateless JWT Authentication:** Every protected `/api/v1/**` route requires a signed JWT validated by Spring Security's OAuth2 Resource Server (`SecurityConfig.java`, `JwtConfig.java`).
- **Google OAuth Verification:** Backend verifies Google ID tokens against the configured `GOOGLE_CLIENT_ID` audience before issuing Booklynn session tokens.
- **Per-User Data Isolation:** All books, files, progress, annotations, shelves, and analytics are scoped to the authenticated user's ID on the backend.
- **Upload Validation & Integrity:** Frontend and backend validate file signatures/extensions and compute SHA-256 checksums (`V22`) for duplicate detection and offline file verification.
- **Private Cloud Storage:** Production assets stored in AWS S3 are accessed via time-limited presigned URLs rather than public buckets.
- **Secret Hygiene:** Secrets (`READING_SANCTUARY_JWT_SECRET`, DB credentials, OAuth client IDs, AWS IAM roles) are injected via environment variables or GitHub Actions OIDC/Secrets and excluded via `.gitignore`.

---

## 15. Deployment

Booklynn includes production CI/CD automation in [`.github/workflows/production-deploy.yml`](.github/workflows/production-deploy.yml):

1. **Validation Gate:** Runs `./mvnw -B test` (JDK 25) and `flutter test` before deployment.
2. **Backend Container (AWS ECS Fargate):** [`backend/reading-sanctuary-api/Dockerfile`](backend/reading-sanctuary-api/Dockerfile) builds a multi-stage JDK 25 -> JRE 25 image running as non-root user `sanctuaryuser` with an `/actuator/health` check, pushed to Amazon ECR and deployed to ECS Fargate.
3. **Frontend Web (AWS S3 + CloudFront):** Builds `flutter build web --release`, syncs static assets to `S3_WEB_BUCKET`, and invalidates CloudFront cache.

For local builds and manual production deployment steps, refer to [`docs/deployment/PRODUCTION_DEPLOYMENT.md`](docs/deployment/PRODUCTION_DEPLOYMENT.md) and [`docs/setup/AWS_SETUP.md`](docs/setup/AWS_SETUP.md).

---

## 16. Roadmap and Future Enhancements

- [x] Multi-format ebook reader (`EPUB`, `PDF`, `DOCX`, `TXT`) with custom fonts, themes, and ToC/Bookmarks drawer
- [x] 11-module Audiobook player with background playback, sleep timer, and Android home-screen widgets
- [x] Reading Calendar, streak freezes, reading pace projections, and Analytics dashboard
- [x] 14 automatic Smart Shelves, 3D Spine View, and individual book sizing
- [x] 25-language localization (`l10n`) and offline-first cursor sync
- [ ] Live device camera OCR integration for `Scan Spines`
- [ ] Full Web FileSystem / IndexedDB parity for audiobook folder scanning
- [ ] Android release build `POST_NOTIFICATIONS` & custom media-notification action icon fix
- [ ] Automated end-to-end integration test suite in CI

---

## 17. Contributing Guidelines

Contributions and bug reports are welcome:

1. Fork the repository and create a descriptive feature or fix branch (`feat/...` or `fix/...`).
2. Keep changes modular and aligned with existing feature boundaries.
3. Verify both backend tests (`./mvnw -B test`) and frontend checks (`flutter analyze && flutter test`) pass before opening a pull request.
4. Open a pull request describing the problem solved, architectural changes, and verification steps run.

---

## 18. License

No `LICENSE` file is currently included in this repository. All rights are reserved by the author until an explicit open-source license is added.

---

## 19. Author, Contact & Documentation Library

**Author:** Anisha Paturi ([@AnishaPaturi](https://github.com/AnishaPaturi))  
**Repository:** [github.com/AnishaPaturi/reading-app](https://github.com/AnishaPaturi/reading-app)

### Engineering Documentation Library

| Category | Document | Description |
|---|---|---|
| **Architecture** | [`SYSTEM_ARCHITECTURE.md`](docs/architecture/SYSTEM_ARCHITECTURE.md) | Multi-tier system architecture & component interactions |
| **Architecture** | [`DATABASE_SCHEMA.md`](docs/architecture/DATABASE_SCHEMA.md) | PostgreSQL relational schema & Flyway overview |
| **Architecture** | [`API_ARCHITECTURE.md`](docs/architecture/API_ARCHITECTURE.md) | REST conventions, JWT lifecycle & endpoint design |
| **Architecture** | [`OFFLINE_SYNC_ARCHITECTURE.md`](docs/architecture/OFFLINE_SYNC_ARCHITECTURE.md) | Cursor delta sync, outbox & conflict resolution |
| **API** | [`API_SPECIFICATION.md`](docs/API_SPECIFICATION.md) | Endpoint specification & payload reference |
| **Setup** | [`DEVELOPMENT_SETUP.md`](docs/setup/DEVELOPMENT_SETUP.md) | Full-stack local development guide |
| **Setup** | [`BACKEND_SETUP.md`](docs/setup/BACKEND_SETUP.md) | Java 25, Maven & Spring Boot setup |
| **Setup** | [`FRONTEND_SETUP.md`](docs/setup/FRONTEND_SETUP.md) | Flutter Web, Android, iOS & Windows setup |
| **Setup** | [`GOOGLE_SIGN_IN_SETUP.md`](docs/GOOGLE_SIGN_IN_SETUP.md) | Google OAuth client configuration guide |
| **Setup** | [`AWS_SETUP.md`](docs/setup/AWS_SETUP.md) | AWS S3, RDS & ECS configuration |
| **Testing** | [`TEST_STRATEGY.md`](docs/testing/TEST_STRATEGY.md) | Testing pyramid & security isolation tests |
| **Testing** | [`API_TESTING.md`](docs/testing/API_TESTING.md) | cURL reference across backend APIs |
| **Testing** | [`END_TO_END_TESTING.md`](docs/testing/END_TO_END_TESTING.md) | End-to-end verification flows |
| **Operations** | [`PRODUCTION_DEPLOYMENT.md`](docs/deployment/PRODUCTION_DEPLOYMENT.md) | Production deployment runbook |
| **Operations** | [`ENVIRONMENT_VARIABLES.md`](docs/deployment/ENVIRONMENT_VARIABLES.md) | Environment variable reference |
| **Operations** | [`DATABASE_BACKUP.md`](docs/deployment/DATABASE_BACKUP.md) | PostgreSQL backup & recovery |
| **Operations** | [`ROLLBACK_GUIDE.md`](docs/deployment/ROLLBACK_GUIDE.md) | Release rollback procedures |
| **Product Guides** | [`Features.md`](Features.md) · [`BOOK.md`](BOOK.md) · [`AUDIO.md`](AUDIO.md) · [`TTS.md`](TTS.md) | Feature plans & subsystem guides |

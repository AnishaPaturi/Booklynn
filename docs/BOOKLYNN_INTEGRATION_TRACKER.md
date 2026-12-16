# Booklynn full-stack integration tracker

The latest full-stack brief governs the integration. The local baseline merges the Phase H branch, the latest Phase G fixes, and the Phase F branch that contains the Phase A, C, and D 3D work. Phase H already includes the Phase B and E work. The earlier integration branch and bundle could not be located in the available checkouts and remote branch list.

| Phase and screens | Integrated baseline | Verification still required |
| --- | --- | --- |
| A · 01–05 | Splash, landing, onboarding, sign-in, sign-up | Fresh setup, returning sign-in, deep links, OAuth and account switching on each platform |
| B · 06–15 | Home, library, search, discovery, book discovery, favorites, details, import, manual add, deleted books | Live catalogue and cover sources, upload and reopen, favorite and delete/restore sync |
| C · 16–24 | Shelf gallery, individual shelf, current reads, TBR, completed, DNF, DNF cinematic, highlights, quotes | GPU rendering on devices and browser, simultaneous edits and reload of real account data |
| D · 25–29 | Reading hub, hybrid reader, read aloud, journal, new journal entry | Real supported ebook and document formats, actual text across reading modes, annotation and progress sync |
| E · 30–39 | Audiobook library, details, audio player, listening player, bookmarks, history, settings, narration sources and playback, voice recorder | Private object storage, audio resume, background playback, controls and recording permissions on physical devices |
| F · 40–47 | Statistics, goals, wrap-up, calendar, activity overview, daily, weekly, and calendar activity | Reconcile real reading and listening sessions across clients, including timezone and offline cases |
| G · 48–52 | Profile, settings, sync settings, notifications, help | Preference persistence, notification permissions and delivery, widget behavior and help links |
| H · 53–65 | Shelf editor, book and audio imports, audio library alias, annotation panel, storage, document workspace, meeting notes, reading assistant, voice writing and voiceover | Validate import and export, transcription, assistant providers and voice entitlements. Phase H previously retired screen 59 Offline Downloads and screen 62 Podcast Studio. Confirm scope before restoring either screen. |

The table maps the screen inventory to the integrated baseline. Row coverage does not establish production readiness or interaction parity.

## Data and release gates

- Production Neon Flyway history was checked read-only through V33. V34 adds catalogue and favorite fields, and V35 adds the nullable bookshelf arrangement column. A rollback of the application can retain the added columns and saved data.
- Local PostgreSQL 18 validated a clean install through V35 and an upgrade from V33 with existing synthetic book and shelf records. Isolated Neon checks exercised the V34 and V35 schema changes on synthetic records.
- The backend regression suite and package passed. A separate PostgreSQL test covered arrangement persistence and account ownership. The focused Flutter suite passed 33 tests across the merged renderer, shelves, reader and analytics.
- The JavaScript web release build and the full 559-test Flutter baseline passed. The subsequent bookshelf regression verifies that a repository created before an account switch cannot send requests with the new account's credentials.
- A local API smoke test imported a text ebook and an MP3 audiobook, then reopened both byte-for-byte in a second session for the same account. An unrelated account was denied access. This run used local file storage.
- Railway currently exposes only a production environment for Booklynn. Staging needs isolated database and object storage configuration, synthetic accounts, and a staging-specific API URL before end-to-end checks.
- Verify that the same account can import, reopen and resume across Android, iOS and web. Verify that another account cannot list, read or modify the first account’s records or files. Cover repeated upload attempts, progress updates from two clients and offline replay.
- Complete a signed iOS device build and Android installation alongside browser checks. Confirm external catalogue, OAuth, notification, voice and AI functionality with the actual configured services.
- Production deployment requires separate approval after staging verification.

# Booklynn — approved native-only storage architecture

Decision: 2026-12-19. This policy supersedes earlier web/PWA and cloud binary storage plans. Implementation and verification remain required.

## Platform and infrastructure
Retain Flutter/Dart iOS and Android, Railway API, existing 17 Neon database domains, Codemagic and Sideloadly. Retire public web/PWA deployment and web build targets after dependency audit; preserve historical source in Git. Do not introduce R2, B2, Supabase, paid services or additional Neon projects without approval. Preserve authentication and existing features/theme.

## Storage contract
Keep EPUB, PDF, audiobook, voice recording, custom model, texture, reference photo and artwork binaries in account-isolated persistent application storage. Never persist binary content, base64 equivalents or file chunks in Neon or Railway. Cloud sync is structured metadata only: titles, authors, ISBN, edition, page counts, chapter metadata, fingerprints, progress, history, statistics, bookmarks, highlights, annotations, notes, reviews, transcripts, summaries, preferences, shelf layout, figurine poses/appearance/accessory configuration and asset references. No device-local absolute paths in shared records. Use stable IDs and file fingerprints for local relinking. Missing files on another device must prompt local import, not imply cloud download. Provide local backup/export and warn about uninstall data loss.

## Voice notes and figurines
Retain recordings locally; sync transcript, duration, timestamp and book/position association. Prefer on-device transcription; external processing must not imply permanent cloud storage. Retain complete figurine editor, AI customization, poses, decorations and undo/redo. Reconstruct from bundled assets and synchronized bounded configuration; unique models/textures remain local and need separate transfer. Do not silently remove features.

## Implementation gates
- Audit Flutter import, playback, sync, widget and native file paths plus all backend upload endpoints and domain routing.
- Implement durable local file storage, account isolation, fingerprint matching, missing-file UI and metadata-only sync with offline queue and conflict handling.
- Reject binary writes server-side, including encoded payloads and fallback paths; coordinate client rollout so existing installed versions do not lose access unexpectedly. Preserve existing records and migrations; no destructive cleanup without explicit authorization and verified export.
- Bound metadata and sync logs; safely compact acknowledged events; monitor aggregate Neon usage (17 databases currently share one project quota).
- Retire active web deployment and web-specific navigation only after checking shared native dependencies. Keep Railway API available to native clients.
- Verify imports, offline reading/listening, notes, voice recording, figurines, account switching, widgets, metadata sync and local relinking on iOS/Android; test rejection of binary uploads and database growth. Run Flutter/backend tests and native builds before production rollout. Physical-device verification is required before declaring complete.

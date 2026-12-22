# Booklynn → Dear, Life

Receiver reference [Dear-Life integration branch](https://github.com/AnishaPaturi/Dear-Life/tree/integration/booklynn-v1), commit babb675. Its BOOKLYNN_INTEGRATION.md defines the wire protocol. This implementation does not require any shared password or shared user identity.

## Configuration and rollout

1. Test on a separate Railway environment and matching Supabase staging instance. Verify the receiver migration, private RPC permissions and Edge deployment before enabling the sender. Apply Booklynn Flyway V49 through V51 in order after V48. These migrations add Booklynn-side tables, views, indexes and triggers. V50 also copies the identifiers and numeric reference values of existing supported milestones. Do not repair, edit or skip an existing migration checksum discrepancy without reviewing that database.
2. Configure Railway DEAR_LIFE_BASE_URL as https://<PROJECT_REF>.supabase.co/functions/v1/booklynn/v1 without a trailing slash. Set DEAR_LIFE_KEY_ID to the active ID in the Edge BOOKLYNN_KEYS JSON object. Set DEAR_LIFE_SIGNING_KEY to the corresponding literal string generated from at least 32 random bytes. These are server-only. Keep the variables absent until staging is ready. An unconfigured backend reports configured=false, refuses pairing and does not run the exporter. Confirm all proxies redact pairing codes, body bytes and signing headers. Set trusted proxy handling for the remote address used to limit pairing attempts.
3. Configure the Flutter build with the existing API_BASE_URL for the correct Railway environment. The web shortcut opens https://dear-life-five.vercel.app/journal/booklynn. During staging open the corresponding preview manually. No credential, pairing code or deep-link secret is stored in the shortcut. Deploy the receiver to that public path before sharing builds.
4. In Dear, Life review permissions and historical scope, save settings and generate a one-time code. In Booklynn open Settings → Connected Apps → Dear, Life, sign in and enter the code. Use Synchronize now to flush queued reader activity and request an export. Other pending native audio metadata uses the existing audio outbox. The backend sends activity after receiving it even if the PWA is closed. No guarantee of continuous native background execution.
5. Verify both devices with the acceptance scenario below. On rollback keep migrations and activity intact. Pause the worker by removing the integration configuration and restarting the backend. For deliberate unlinking, use Disconnect first or revoke from the PWA. A pending revocation must be confirmed when connectivity returns.

## Authenticated Railway API

The existing Spring Security JWT subject identifies the account. Accept no account ID in a pairing body. All endpoints are relative to /api/v1/dear-life.

- POST /pair with {"code":"<20 lowercase hex>"} exchanges the code once and returns local status. Five attempts per account and ten per remote address per minute. A lost pair response may require revoking the uncertain link in Dear, Life before trying again.
- GET /status returns configured and connected. For a link it also returns state, connectionId, linked, permissions, timezone, history, lastAttempt, lastSync, pending, failed, finished and error. Status reflects the worker's most recent observation. Manual and periodic refresh do not themselves confirm delivery.
- POST /sync with {} returns {"queued":true}. It schedules a fresh reconciliation and resets eligible failed items. A recent worker attempt can return 409 not_ready. Retry after ten seconds.
- POST /disconnect with {} freezes delivery first, then revokes the remote link. 503 revoking means the worker must finish revocation. A remote rejection for an already revoked link is terminal. Previously imported data stays in Dear, Life unless explicitly purged there.

## Source records and privacy

V49 tracks canonical current source rows, with one owner/kind/record outbox row per source aggregate. Each committed source change supersedes an undelivered version. Revision and event UUID remain stable on transport retries. The queue holds IDs, revision, digest, scheduling and delivery state, without a second copy of content. The exporter builds the allowed full snapshot at send time. It replaces a changed in-flight payload with a higher revision and fresh ID. Link leases are 100 seconds. Batches are at most 25 events and 131072 UTF-8 bytes. Entries beyond either limit remain pending for the next batch. Pending rows use bounded jitter and move to failed after 12 delivery attempts. The scheduler polls idle accounts at roughly 30-second intervals under light load. The PWA and Booklynn refresh independently.

| Source | Export |
| --- | --- |
| activity_sessions | Reading and listening segments with reported seconds, pages where observed, corrections and deletions |
| local_audio_journal | Finished local listening sessions with listened_ms, excluding bookmarks and notes |
| books | Completion and reversal, optional reading status and 100-point rating converted to five-point scale |
| canonical_reading_positions | Reading percentage checkpoint |
| reading_goals | Active targets and achievement or reversal via ReadingGoalService |
| ReadingStreakService | Current streak under the linked timezone and Booklynn freeze rules |
| dear_life_milestone | Book count, streak thresholds and weekly page achievements. Only numeric references and fixed labels are exported. Muting notifications does not override a connected account's streak grant. |
| book_notes | REFLECTION uses journal permission. Other categories use notes. Only the body is shared. |
| book_highlights and annotations | Selected passages need highlights. User comments need annotations. Each has a separate event. |
| illustrated_reviews | Reviews permission and per-review sharing required. Only visible My Review body text is exported. |
| book_reviews | Plain-text review under reviews, independent of ratings |
| voice_notes | Title and whole-second duration under voice, excluding transcripts, file references and recording data |
| books, authors and audiobooks | Optional title and author, filtered for path-like and encoded strings |

The native reading store keeps owner-specific offline activity and reuses the same UUID on upload. Pending local reading rows can pick up a remote book mapping after import. Page events need an actual Booklynn file ID. The visibility sampler stops credit after five minutes at the same location. Activity is recorded in segments, so the receiver may show several short rows for one sitting. The local audio journal and remote activity streams use their source IDs. Confirm mixed local and legacy playback does not emit both for a single sitting on target devices.

Journal categories are opt-in. The active grants filter both the source view and event construction. The worker refreshes grants before each batch. A newly granted permission triggers history reconciliation scoped by the Dear, Life settings. Revocation stops new exports and does not purge prior imports. V51 queues empty, revisioned deletions for previously queued journal sources when deleted, cleared or reclassified, including soft-deleted books. Restoring a shared item queues a higher revision. Deploy the updated Dear Life receiver before the sender. Deletions require the original grant. While disconnected or after revocation, remove the import directly in Dear Life. The sender skips blank, oversized (over 4000 characters), URL-like, file-like or encoded journal text instead of truncating or sending it. In Illustrated Review Studio, enable sharing and save after checking My Review for excerpts copied from notes. Saving with sharing off or hiding My Review withdraws the import. Only the visible section in sectionOrder with privacy_settings.shareWithDearLife set to true qualifies. Design files, other sections and embedded source records stay local to Booklynn. No recording bytes are exported.

Streaks and active goals are checked on reconciliation and approximately every five minutes while linked. Goal completion changes are sent on the same goal revision stream. Dear, Life can also compute a separate local streak from imported sessions. Events require Booklynn backend source records. On-device-only notes are not uploaded by this worker. Older muted milestones with no recorded source cannot be recovered.

Remaining coverage includes audio percentage, goal removals, cover references, optional shelves, favourites and challenges. Completion dates stored without time have midnight UTC precision. Broad history scans and reconciliation require volume testing. Status reports count current outbox rows. Manual sync does not force a phone that is offline to send its local queue.

## Reproducible checks

Run mvn -o test in backend/reading-sanctuary-api using an isolated local PostgreSQL test schema. Run flutter analyze --no-fatal-infos and flutter test in frontend/reading_sanctuary_app. Never target production.

For cross-project tests use Node 24, PostgreSQL 18 tools on PATH (or PGBIN), JDK 25 and the Dear-Life checkout with npm ci. Use the Booklynn Maven test classpath including target/classes and target/test-classes.

- Run com.readingsanctuary.api.dearlife.DearLifeContractTest and pipe its standard output directly to node tool/check_dear_life.mjs <absolute Dear-Life/supabase/functions/booklynn/handler.ts>. It emits a disposable signed fixture for the actual TypeScript verifier. No live secrets are used.
- From the Dear-Life checkout run node <Booklynn>/tool/check_dear_life_sql.mjs to test migrations and trigger behavior. To exercise the worker as well, append the Java executable path and the path of a Java argument file containing -classpath, the quoted absolute test classpath, and com.readingsanctuary.api.dearlife.DearLifeWorkerProbe. Use forward slashes in Windows argument files. The harness starts two independent temporary PostgreSQL clusters. It injects a seven-day streak and achieved goal to test export, while the deployed worker uses the existing analytics services. A loopback bridge signs test calls, so this test does not verify hosted TLS, Railway networking, real JWT login or production permissions.

For signed-device acceptance use disposable accounts. Verify 35 reading minutes plus 20 listening minutes, replay, correction to 40 combined, automatic planner refresh, updates after airplane mode, timezone boundaries, token refresh and account switching. Verify that linking, grant withdrawal, history scope, both disconnect modes and offline revocation work before production release.

## Local verification results

- All 259 Maven tests passed with 50 migrations applied to an isolated PostgreSQL schema. All 638 Flutter tests passed at the V49 checkpoint. V50 changes are backend-only. Flutter analysis had 320 informational findings, zero warnings and zero errors.
- The Java fixture and actual Dear, Life handler agreed on three signed events including Unicode metadata and rejected an altered request. This verifier check used a stub persistence adapter.
- With two temporary PostgreSQL clusters the worker paired, replayed an accepted event after a dropped acknowledgement, then exported audio and a correction. The receiver returned duplicate on retry and totals of 35, 55 and 40 minutes at successive reports. Disconnect froze outstanding delivery. SQL tests verified revision increments, deletion markers, local audio and completion. These tests used a test-only signing bridge and simulated login.
- The V50 probe checked the journal permission boundary, edits, exclusion of transcripts and storage references, voice metadata, streak and goal payloads and milestone delivery. Two additional batches delivered twelve 3800-character Unicode notes with exact content and no change to reading totals. Muted milestone consent is covered by the Spring integration suite.
- No production migration, hosted delivery, signed mobile installation or real user pairing was performed.

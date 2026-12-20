# Historical storage investigation

**Superseded by [the approved native-only storage policy](NATIVE_ONLY_STORAGE_POLICY.md).** The measurements below were taken before the reported reset. They are not current database usage. Do not provision a bucket, migrate files to cloud storage or run the binary test against production. The legacy loopback test is evidence of previous API behaviour, not acceptance for the native-only architecture.

The active plan is to keep private files in persistent, account-specific native storage, sync structured metadata and stable fingerprints only, offer local relinking and backup, and test cloud rejection of binary uploads. Those changes remain pending. Audit live quotas, provider operations and data retention independently before any rollout.

## Archived proposal

Production remains unchanged. This plan has no execution approval. No production database changes, bucket provisioning, billing changes, artifact upload, main-branch push or deployment are part of the local work.

## Observations

- Railway was serving commit `eb18f6a`. During a disposable-account test, a second session could read a newly created shelf. Both the figurine POST and an original 92,927-byte M4B upload returned HTTP 500. The matching PostgreSQL errors on Railway reported the 1,024 MB project size limit. The disposable account deletion returned HTTP 204.
- Neon read-only table diagnostics reported 849 MB for `neondb.public.book_file_chunks`. This is relation size. It does not identify orphaned data or bytes safe to reclaim. Other database domains on the same project compete for the same capacity.
- The Railway service exposes no configured book object storage variables. The current fallback stores file chunks in PostgreSQL. Cover assets may use separate database storage. Keep small transactional records in Neon.
- The AI gateway separately reported FAILED with fallbackUsed true. No live provider output was verified. The database findings do not establish the cause of the provider failure.

## Proposed recovery sequence

1. Review the Neon usage dashboard, available restore window and cost of temporary headroom with the owner. Capture backups of every affected domain, the binary records and Flyway history. Verify restoration on an isolated clone. A full branch can reject metadata writes even after a new bucket is enabled. A branch in the same full project may also lack sufficient working space.
2. Inventory assets, chunks, pending uploads, active and trashed records, shared links, covers, and queued cleanup. Use read-only transactions, aggregate counts and an access-controlled manifest. Never log object names or user content. Compare lengths and chunk order. Investigate missing data separately. The diagnostic below applies to the database with the V-series file tables.
3. Review private S3-compatible storage in the same region as Railway. Get actual estimates for storage, requests, egress, backups, temporary duplicate copies, version retention and Railway volumes before authorizing provisioning. Preserve Railway API authentication and the existing Neon domain architecture. Do not request personal cloud credentials from readers.
4. In staging configure the existing Spring adapter using Railway secrets `BOOK_OBJECT_STORAGE_ENABLED`, `BOOK_OBJECT_STORAGE_ENDPOINT`, `BOOK_OBJECT_STORAGE_BUCKET`, `BOOK_OBJECT_STORAGE_REGION`, `BOOK_OBJECT_STORAGE_ACCESS_KEY` and `BOOK_OBJECT_STORAGE_SECRET_KEY`. Require private HTTPS access and least privilege. Never put secrets in Flutter, logs or Git.
5. Verify new uploads, cancellation and expiry, metadata confirmation, legacy reads and deletion queues in staging. The adapter checks object storage before database fallback on missing keys. Test both key conventions for book files and assets. Validate cover reads separately. Test range reads near the end of a large file and measure object-store egress. The current generic stream may read and discard earlier bytes. Plan native object range requests if needed.
6. For each eligible legacy object, stream chunks in index order to an immutable staging key. Compare byte counts and SHA-256 from source and a complete read-back. Check the asset version and references again before publishing under the original key. Skip changed records and concurrent deletions. Keep an idempotent manifest with resumable checkpoints and explicit failure states. Keep the original data throughout acceptance.
7. Rehearse a rollback. Preserve bucket reads for bucket-only uploads and reconcile those objects before disabling the adapter. A blind switch-off would hide new files. Stop migration on checksum, authorization or playback failures.
8. Only with separate approval, cut over new production writes and migrate verified records in small batches. Confirm working headroom first. Verify original and new records from two clients. Any later data removal requires a reviewed list of exact objects, verified backups, explicit approval and a retention window. Logical row deletion may leave physical storage allocated. Review safe reclamation with Neon before taking action.

## Read-only clone validation

```sql
BEGIN READ ONLY;
WITH sizes AS (
  SELECT storage_key, count(*) AS n, min(chunk_index) AS first_idx,
         max(chunk_index) AS last_idx, sum(octet_length(content)) AS bytes
  FROM book_file_chunks GROUP BY storage_key
)
SELECT count(*) AS asset_count, sum(a.byte_size) AS expected_bytes,
       sum(s.bytes) AS actual_bytes,
       count(*) FILTER (WHERE s.bytes IS DISTINCT FROM a.byte_size
                         OR first_idx <> 0 OR last_idx + 1 <> n) AS needs_review
FROM book_file_assets a LEFT JOIN sizes s USING (storage_key);
ROLLBACK;
```

## Local test recipe

Use a dedicated local PostgreSQL schema and a local Spring server bound to 127.0.0.1 port 18167. Ensure production connection settings are absent. From `backend/reading-sanctuary-api`, with Python 3.11+, requests and FFmpeg installed, run `python qa/local_audio_sync.py /path/to/fixture.m4b /path/to/embedded.jpg`. Use an M4B with an embedded JPEG and at least 2 KiB of audio. The script creates its own account, registers two clients, verifies a shelf and versioned figure round trip, uploads by chunks, checks three byte ranges, compares the complete download hash, decodes the first eight seconds, compares the exact JPEG and reads back a timestamped book change. It requests removal of that account in a finally block. This exercises the API on one host. Native clients, provider credentials, live object storage and background playback require additional checks.

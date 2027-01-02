-- Refresh metadata for already exported status records without widening history permissions.
UPDATE dear_life_outbox q
SET state='pending', revision=q.revision+1, eid=gen_random_uuid(),
    created=clock_timestamp(), next_at=now(), attempts=0, digest=NULL, error=NULL
FROM dear_life_link l, books b
WHERE q.account=l.account AND l.state='active' AND l.grants ? 'metadata'
  AND l.grants ? 'status' AND q.kind='status' AND q.state='delivered' AND NOT q.removed
  AND b.id=q.rid AND b.created_by=q.account AND b.deleted_at IS NULL;

CREATE TRIGGER dl_cover_refresh
AFTER UPDATE OF cover_storage_key, original_cover_reference_url, isbn ON books
FOR EACH ROW WHEN (OLD.cover_storage_key IS DISTINCT FROM NEW.cover_storage_key
 OR OLD.original_cover_reference_url IS DISTINCT FROM NEW.original_cover_reference_url
 OR OLD.isbn IS DISTINCT FROM NEW.isbn)
EXECUTE FUNCTION dl_enqueue('status');

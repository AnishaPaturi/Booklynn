-- Book metadata has a separate permission from reading status.
-- Keep the original search reference; cache separately verified cover artwork.
CREATE TABLE dear_life_cover_lookup (
 book_id uuid PRIMARY KEY REFERENCES books(id) ON DELETE CASCADE,
 title text NOT NULL, author text NOT NULL,
 cover text CHECK (cover IS NULL OR length(cover)<=90000),
 attempts integer NOT NULL DEFAULT 0,
 next_at timestamptz NOT NULL DEFAULT now()
);

CREATE OR REPLACE VIEW dear_life_export AS
 SELECT s.account,s.kind,s.rid,s.occurred,s.book_id,s.ending,s.seconds,s.pages,
 CASE WHEN a.value IS NOT NULL THEN s.extra||jsonb_build_object('achieved',a.value=1)
 ELSE s.extra END extra
 FROM dear_life_source s LEFT JOIN dear_life_achievement a
 ON s.kind='goal' AND a.kind='goal' AND a.account=s.account AND a.rid=s.rid
 UNION ALL
 SELECT account,kind,rid,occurred,NULL::uuid,NULL::timestamptz,NULL::integer,NULL::integer,
 jsonb_build_object('days',value) FROM dear_life_achievement WHERE kind='streak'
 UNION ALL
 SELECT j.account,j.kind,j.rid,j.occurred,j.book_id,NULL::timestamptz,NULL::integer,NULL::integer,j.extra
 FROM dear_life_journal j JOIN dear_life_link l ON l.account=j.account
 WHERE l.state='active' AND jsonb_exists(l.grants,j.permission)
 UNION ALL
 SELECT b.created_by,'metadata'::text,b.id,b.updated_at,b.id,NULL::timestamptz,NULL::integer,NULL::integer,
        '{}'::jsonb
 FROM books b JOIN dear_life_link l ON l.account=b.created_by
 WHERE b.deleted_at IS NULL AND b.reading_status::text<>'DELETED'
   AND l.state='active' AND jsonb_exists(l.grants,'metadata')
   AND (l.history=0 OR b.updated_at >=
       ((l.linked AT TIME ZONE l.zone)::date - (l.history-1))::timestamp AT TIME ZONE l.zone);

-- Existing books within the connection's authorized history window.
INSERT INTO dear_life_outbox(account,kind,rid,occurred)
 SELECT account,kind,rid,occurred FROM dear_life_export WHERE kind='metadata'
 ON CONFLICT(account,kind,rid) DO NOTHING;

-- Do not manufacture a status change when cover metadata changes.
DROP TRIGGER dl_cover_refresh ON books;
CREATE FUNCTION dl_enqueue_book_metadata() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF TG_OP='UPDATE' THEN
  IF OLD.title IS NOT DISTINCT FROM NEW.title
   AND OLD.cover_storage_key IS NOT DISTINCT FROM NEW.cover_storage_key
   AND OLD.original_cover_reference_url IS NOT DISTINCT FROM NEW.original_cover_reference_url
   AND OLD.isbn IS NOT DISTINCT FROM NEW.isbn
   AND OLD.deleted_at IS NOT DISTINCT FROM NEW.deleted_at THEN
   RETURN NULL;
  END IF;
 END IF;
 INSERT INTO dear_life_outbox AS q(account,kind,rid,occurred)
 SELECT account,kind,rid,occurred FROM dear_life_export
 WHERE kind='metadata' AND account=NEW.created_by AND rid=NEW.id
 ON CONFLICT(account,kind,rid) DO UPDATE SET revision=q.revision+1,eid=gen_random_uuid(),
  occurred=excluded.occurred,created=clock_timestamp(),removed=false,state='pending',
  attempts=0,next_at=now(),digest=NULL,error=NULL;
 RETURN NULL;
END $$;
CREATE TRIGGER dl_book_metadata AFTER INSERT OR UPDATE OF title,cover_storage_key,original_cover_reference_url,isbn,deleted_at
 ON books FOR EACH ROW EXECUTE FUNCTION dl_enqueue_book_metadata();

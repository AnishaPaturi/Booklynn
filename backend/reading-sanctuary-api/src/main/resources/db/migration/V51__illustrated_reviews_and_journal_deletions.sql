CREATE OR REPLACE VIEW dear_life_journal AS
 SELECT b.created_by account,'note'::text kind,n.id rid,n.created_at occurred,n.book_id,
        jsonb_build_object('text',n.content) extra,'notes' permission
 FROM book_notes n JOIN books b ON b.id=n.book_id
 WHERE b.deleted_at IS NULL AND nullif(trim(n.content),'') IS NOT NULL AND upper(n.note_category)<>'REFLECTION'
 UNION ALL
 SELECT b.created_by,'reflection',n.id,n.created_at,n.book_id,jsonb_build_object('text',n.content),'journal'
 FROM book_notes n JOIN books b ON b.id=n.book_id
 WHERE b.deleted_at IS NULL AND nullif(trim(n.content),'') IS NOT NULL AND upper(n.note_category)='REFLECTION'
 UNION ALL
 SELECT b.created_by,'review',r.id,r.created_at,r.book_id,jsonb_build_object('text',r.review),'reviews'
 FROM book_reviews r JOIN books b ON b.id=r.book_id
 WHERE b.deleted_at IS NULL AND nullif(trim(r.review),'') IS NOT NULL
 UNION ALL
 SELECT b.created_by,'highlight',h.id,h.created_at,h.book_id,jsonb_build_object('text',h.selected_text),'highlights'
 FROM book_highlights h JOIN books b ON b.id=h.book_id WHERE b.deleted_at IS NULL AND nullif(trim(h.selected_text),'') IS NOT NULL
 UNION ALL
 SELECT b.created_by,'annotation',h.id,h.created_at,h.book_id,jsonb_build_object('text',h.annotation_note),'annotations'
 FROM book_highlights h JOIN books b ON b.id=h.book_id
 WHERE b.deleted_at IS NULL AND nullif(trim(h.annotation_note),'') IS NOT NULL
 UNION ALL
 SELECT a.user_id,'annotation',a.id,a.created_at,a.book_id,jsonb_build_object('text',a.note_text),'annotations'
 FROM annotations a JOIN books b ON b.id=a.book_id AND b.created_by=a.user_id
 WHERE b.deleted_at IS NULL AND nullif(trim(a.note_text),'') IS NOT NULL
 UNION ALL
 SELECT a.user_id,'highlight',a.id,a.created_at,a.book_id,jsonb_build_object('text',a.selected_text),'highlights'
 FROM annotations a JOIN books b ON b.id=a.book_id AND b.created_by=a.user_id
 WHERE b.deleted_at IS NULL AND a.type IN ('HIGHLIGHT','QUOTE') AND nullif(trim(a.selected_text),'') IS NOT NULL
 UNION ALL
 SELECT v.user_id,'voice',v.id,v.created_at,v.book_id,
        jsonb_build_object('label',v.title,'seconds',v.duration_ms/1000),'voice'
 FROM voice_notes v JOIN books b ON b.id=v.book_id AND b.created_by=v.user_id
 WHERE b.deleted_at IS NULL
 UNION ALL
 SELECT user_id,'milestone',id,created_at,NULL::uuid,
 jsonb_build_object('label',CASE kind
  WHEN 'BOOK_MILESTONE' THEN reference_id||' books completed'
  WHEN 'STREAK_MILESTONE' THEN reference_id||'-day reading streak'
  WHEN 'WEEKLY_PAGES_MILESTONE' THEN reference_id||' pages read this week'
 END),'streaks'
 FROM dear_life_milestone WHERE reference_id ~ '^[0-9]{1,9}$'
 AND kind IN ('BOOK_MILESTONE','STREAK_MILESTONE','WEEKLY_PAGES_MILESTONE')
 UNION ALL
 SELECT r.user_id,'illustratedReview',r.id,r.created_at,r.book_id,
   jsonb_build_object('text',r.document_json#>>'{sections,myReview,body}'),'reviews'
 FROM illustrated_reviews r JOIN books b ON b.id=r.book_id AND b.created_by=r.user_id
 WHERE b.deleted_at IS NULL AND NOT r.is_deleted
 AND r.privacy_settings @> '{"shareWithDearLife":true}'
 AND r.document_json#>'{sections,myReview,visible}'='true'::jsonb
 AND r.document_json->'sectionOrder' ? 'myReview'
 AND jsonb_typeof(r.document_json#>'{sections,myReview,body}')='string'
 AND length(trim(r.document_json#>>'{sections,myReview,body}')) BETWEEN 1 AND 4000;

-- Queue only changes to identities already known to this account.
CREATE FUNCTION dl_remove_journal(owner_id uuid, source_id uuid, kinds text[]) RETURNS void
LANGUAGE sql AS $$
 UPDATE dear_life_outbox q SET removed=true,revision=revision+1,eid=gen_random_uuid(),
   created=clock_timestamp(),state='pending',attempts=0,next_at=now(),digest=NULL,error=NULL
 WHERE account=owner_id AND rid=source_id AND kind=ANY(kinds) AND NOT removed
$$;

CREATE FUNCTION dl_sync_book_journal() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE item record;
BEGIN
 IF TG_OP='DELETE' OR NEW.deleted_at IS NOT NULL THEN
   FOR item IN SELECT * FROM dear_life_journal WHERE account=OLD.created_by AND book_id=OLD.id
   LOOP
     PERFORM dl_remove_journal(item.account,item.rid,ARRAY[item.kind]);
   END LOOP;
 ELSE
   INSERT INTO dear_life_outbox AS q(account,kind,rid,occurred)
   SELECT account,kind,rid,occurred FROM dear_life_export
    WHERE account=NEW.created_by AND book_id=NEW.id AND kind IN
      ('note','reflection','highlight','annotation','review','illustratedReview','voice')
   ON CONFLICT(account,kind,rid) DO UPDATE SET revision=q.revision+1,eid=gen_random_uuid(),
    removed=false,created=clock_timestamp(),state='pending',attempts=0,next_at=now(),digest=NULL,error=NULL;
 END IF;
 IF TG_OP='DELETE' THEN RETURN OLD; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER dl_book_delete BEFORE DELETE ON books FOR EACH ROW EXECUTE FUNCTION dl_sync_book_journal();
CREATE TRIGGER dl_book_hide BEFORE UPDATE OF deleted_at ON books FOR EACH ROW
 WHEN (OLD.deleted_at IS NULL AND NEW.deleted_at IS NOT NULL) EXECUTE FUNCTION dl_sync_book_journal();
CREATE TRIGGER dl_book_restore AFTER UPDATE OF deleted_at ON books FOR EACH ROW
 WHEN (OLD.deleted_at IS NOT NULL AND NEW.deleted_at IS NULL) EXECUTE FUNCTION dl_sync_book_journal();

CREATE OR REPLACE FUNCTION dl_journal_enqueue() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE item record;
BEGIN
 IF TG_TABLE_NAME='dear_life_achievement' THEN
   INSERT INTO dear_life_outbox AS q(account,kind,rid,occurred)
   VALUES(NEW.account,NEW.kind,NEW.rid,NEW.occurred)
   ON CONFLICT(account,kind,rid) DO UPDATE SET revision=q.revision+1,eid=gen_random_uuid(),
    removed=false,occurred=excluded.occurred,created=clock_timestamp(),state='pending',attempts=0,next_at=now(),digest=NULL,error=NULL;
   RETURN NULL;
 END IF;
 IF TG_OP<>'INSERT' THEN
   FOR item IN SELECT q.account,q.kind FROM dear_life_outbox q
     WHERE q.rid=OLD.id AND q.kind=ANY(TG_ARGV) AND NOT q.removed
       AND q.account=(SELECT created_by FROM books WHERE id=OLD.book_id)
       AND NOT EXISTS (SELECT FROM dear_life_journal j
         WHERE j.account=q.account AND j.kind=q.kind AND j.rid=q.rid)
   LOOP
     PERFORM dl_remove_journal(item.account,OLD.id,ARRAY[item.kind]);
   END LOOP;
 END IF;
 IF TG_OP='DELETE' THEN RETURN NULL; END IF;
 FOR item IN SELECT j.* FROM dear_life_journal j JOIN dear_life_link l ON l.account=j.account
   WHERE j.rid=NEW.id AND l.state='active' AND jsonb_exists(l.grants,j.permission)
   AND j.kind=ANY(TG_ARGV)
 LOOP
   INSERT INTO dear_life_outbox AS q(account,kind,rid,occurred)
   VALUES(item.account,item.kind,item.rid,item.occurred)
   ON CONFLICT(account,kind,rid) DO UPDATE SET revision=q.revision+1,eid=gen_random_uuid(),
    removed=false,occurred=excluded.occurred,created=clock_timestamp(),state='pending',attempts=0,next_at=now(),digest=NULL,error=NULL;
 END LOOP;
 RETURN NULL;
END $$;

CREATE TRIGGER dl_illustrated AFTER INSERT OR UPDATE OR DELETE ON illustrated_reviews
 FOR EACH ROW EXECUTE FUNCTION dl_journal_enqueue('illustratedReview');
CREATE TRIGGER dl_notes_delete AFTER DELETE ON book_notes
 FOR EACH ROW EXECUTE FUNCTION dl_journal_enqueue('note','reflection');
CREATE TRIGGER dl_annotations_delete AFTER DELETE ON annotations
 FOR EACH ROW EXECUTE FUNCTION dl_journal_enqueue('annotation','highlight');
CREATE TRIGGER dl_highlights_delete AFTER DELETE ON book_highlights
 FOR EACH ROW EXECUTE FUNCTION dl_journal_enqueue('annotation','highlight');
CREATE TRIGGER dl_reviews_delete AFTER DELETE ON book_reviews
 FOR EACH ROW EXECUTE FUNCTION dl_journal_enqueue('review');
CREATE TRIGGER dl_voice_delete AFTER DELETE ON voice_notes
 FOR EACH ROW EXECUTE FUNCTION dl_journal_enqueue('voice');

-- Repair previously exported rows whose sources vanished before these triggers existed.
SELECT dl_remove_journal(q.account,q.rid,ARRAY[q.kind]) FROM dear_life_outbox q
 WHERE NOT removed AND kind IN ('note','reflection','highlight','annotation','review','voice')
 AND NOT EXISTS (SELECT FROM dear_life_journal j WHERE j.account=q.account AND j.kind=q.kind AND j.rid=q.rid);

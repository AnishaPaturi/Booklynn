-- Only source references go into the queue. Text stays in its original table.
CREATE TABLE dear_life_achievement (
 account uuid REFERENCES dear_life_link(account) ON DELETE CASCADE,
 kind text NOT NULL CHECK(kind IN ('goal','streak')),
 rid uuid NOT NULL, value integer NOT NULL,
 occurred timestamptz NOT NULL DEFAULT now(),
 PRIMARY KEY(account,kind,rid)
);
ALTER TABLE dear_life_link ADD COLUMN metrics_due timestamptz DEFAULT now();

-- An achievement survives dismissal of a notification. No notification text is stored.
CREATE TABLE dear_life_milestone (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
 kind text NOT NULL, dedupe_key text NOT NULL, reference_id text NOT NULL,
 created_at timestamptz NOT NULL DEFAULT now(), UNIQUE(user_id,dedupe_key)
);
INSERT INTO dear_life_milestone(id,user_id,kind,dedupe_key,reference_id,created_at)
 SELECT id,user_id,kind,dedupe_key,reference_id,created_at FROM notifications
 WHERE category='MILESTONES' AND reference_id ~ '^[0-9]{1,9}$'
 AND kind IN ('BOOK_MILESTONE','STREAK_MILESTONE','WEEKLY_PAGES_MILESTONE');

CREATE VIEW dear_life_journal AS
 SELECT b.created_by account,'note'::text kind,n.id rid,n.created_at occurred,n.book_id,
        jsonb_build_object('text',n.content) extra,'notes' permission
 FROM book_notes n JOIN books b ON b.id=n.book_id
 WHERE b.deleted_at IS NULL AND upper(n.note_category)<>'REFLECTION'
 UNION ALL
 SELECT b.created_by,'reflection',n.id,n.created_at,n.book_id,jsonb_build_object('text',n.content),'journal'
 FROM book_notes n JOIN books b ON b.id=n.book_id
 WHERE b.deleted_at IS NULL AND upper(n.note_category)='REFLECTION'
 UNION ALL
 SELECT b.created_by,'review',r.id,r.created_at,r.book_id,jsonb_build_object('text',r.review),'reviews'
 FROM book_reviews r JOIN books b ON b.id=r.book_id
 WHERE b.deleted_at IS NULL AND nullif(trim(r.review),'') IS NOT NULL
 UNION ALL
 SELECT b.created_by,'highlight',h.id,h.created_at,h.book_id,jsonb_build_object('text',h.selected_text),'highlights'
 FROM book_highlights h JOIN books b ON b.id=h.book_id WHERE b.deleted_at IS NULL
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
 AND kind IN ('BOOK_MILESTONE','STREAK_MILESTONE','WEEKLY_PAGES_MILESTONE');

CREATE VIEW dear_life_export AS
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
 WHERE l.state='active' AND jsonb_exists(l.grants,j.permission);

CREATE FUNCTION dl_journal_enqueue() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE item record;
BEGIN
 IF TG_TABLE_NAME='dear_life_achievement' THEN
   INSERT INTO dear_life_outbox AS q(account,kind,rid,occurred)
   VALUES(NEW.account,NEW.kind,NEW.rid,NEW.occurred)
   ON CONFLICT(account,kind,rid) DO UPDATE SET revision=q.revision+1,eid=gen_random_uuid(),
    occurred=excluded.occurred,created=clock_timestamp(),state='pending',attempts=0,next_at=now(),digest=NULL,error=NULL;
   RETURN NULL;
 END IF;
 FOR item IN SELECT j.* FROM dear_life_journal j JOIN dear_life_link l ON l.account=j.account
   WHERE j.rid=NEW.id AND l.state='active' AND jsonb_exists(l.grants,j.permission)
   AND j.kind=ANY(TG_ARGV)
 LOOP
   INSERT INTO dear_life_outbox AS q(account,kind,rid,occurred)
   VALUES(item.account,item.kind,item.rid,item.occurred)
   ON CONFLICT(account,kind,rid) DO UPDATE SET revision=q.revision+1,eid=gen_random_uuid(),
    occurred=excluded.occurred,created=clock_timestamp(),state='pending',attempts=0,next_at=now(),digest=NULL,error=NULL;
 END LOOP;
 RETURN NULL;
END $$;

CREATE TRIGGER dl_notes AFTER INSERT OR UPDATE OF content,note_category ON book_notes
 FOR EACH ROW EXECUTE FUNCTION dl_journal_enqueue('note','reflection');
CREATE TRIGGER dl_annotations AFTER INSERT OR UPDATE OF note_text,selected_text,type ON annotations
 FOR EACH ROW EXECUTE FUNCTION dl_journal_enqueue('annotation','highlight');
CREATE TRIGGER dl_highlights AFTER INSERT OR UPDATE OF selected_text,annotation_note ON book_highlights
 FOR EACH ROW EXECUTE FUNCTION dl_journal_enqueue('annotation','highlight');
CREATE TRIGGER dl_reviews AFTER INSERT OR UPDATE OF review ON book_reviews
 FOR EACH ROW EXECUTE FUNCTION dl_journal_enqueue('review');
CREATE TRIGGER dl_voice AFTER INSERT OR UPDATE OF title,duration_ms ON voice_notes
 FOR EACH ROW EXECUTE FUNCTION dl_journal_enqueue('voice');
CREATE FUNCTION dl_capture_milestone() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 INSERT INTO dear_life_milestone(id,user_id,kind,dedupe_key,reference_id,created_at)
 VALUES(NEW.id,NEW.user_id,NEW.kind,NEW.dedupe_key,NEW.reference_id,NEW.created_at)
 ON CONFLICT(user_id,dedupe_key) DO NOTHING;
 RETURN NULL;
END $$;
CREATE TRIGGER dl_notification AFTER INSERT ON notifications FOR EACH ROW
 WHEN (NEW.category='MILESTONES' AND NEW.reference_id ~ '^[0-9]{1,9}$'
 AND NEW.kind IN ('BOOK_MILESTONE','STREAK_MILESTONE','WEEKLY_PAGES_MILESTONE'))
 EXECUTE FUNCTION dl_capture_milestone();
CREATE TRIGGER dl_milestone AFTER INSERT ON dear_life_milestone
 FOR EACH ROW EXECUTE FUNCTION dl_journal_enqueue('milestone');
CREATE TRIGGER dl_achievement AFTER INSERT OR UPDATE ON dear_life_achievement
 FOR EACH ROW EXECUTE FUNCTION dl_journal_enqueue();

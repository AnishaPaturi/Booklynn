-- Private Railway-side state. No destination credentials or journal text.
CREATE TABLE dear_life_link (
 account uuid PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
 connection_id uuid UNIQUE NOT NULL,
 linked timestamptz NOT NULL, zone text NOT NULL, history integer NOT NULL,
 grants jsonb NOT NULL, request_id uuid, finished boolean NOT NULL DEFAULT false,
 state text NOT NULL CHECK (state IN ('active','revoking','revoked')),
 attempted timestamptz, synced timestamptz, next_poll timestamptz NOT NULL DEFAULT now(),
 lease uuid, error text
);
CREATE TABLE dear_life_outbox (
 account uuid REFERENCES dear_life_link(account) ON DELETE CASCADE,
 kind text, rid uuid, revision bigint NOT NULL DEFAULT 1,
 eid uuid UNIQUE NOT NULL DEFAULT gen_random_uuid(),
 created timestamptz NOT NULL DEFAULT clock_timestamp(),
 occurred timestamptz NOT NULL, removed boolean NOT NULL DEFAULT false,
 state text NOT NULL DEFAULT 'pending', attempts integer NOT NULL DEFAULT 0,
 next_at timestamptz NOT NULL DEFAULT now(), digest text, error text,
 PRIMARY KEY(account,kind,rid)
);
CREATE INDEX dl_ready ON dear_life_outbox(account,state,next_at);
CREATE TABLE dear_life_pair_limit (
 bucket text PRIMARY KEY, starts timestamptz NOT NULL, attempts integer NOT NULL
);

-- No sensitive data in the queue. Rehydrate the current authorized fact on delivery.
CREATE VIEW dear_life_source AS
SELECT s.user_id account, lower(s.kind) kind, s.event_id rid, s.started_at occurred,
 s.book_id, s.ended_at ending, s.duration_seconds seconds,
 CASE WHEN s.kind='READING' THEN (SELECT count(*)::int FROM page_read_events p
   WHERE p.user_id=s.user_id AND p.book_id=s.book_id AND p.observed_at>s.started_at
   AND p.observed_at<=s.ended_at + interval '1 millisecond') END pages,
 '{}'::jsonb extra
FROM activity_sessions s
UNION ALL
SELECT user_id,'audio',entry_id,created_at,book_id,ended_at,
 least(listened_ms/1000,floor(extract(epoch FROM ended_at-created_at)))::int,NULL,'{}'::jsonb
FROM local_audio_journal WHERE kind='session' AND NOT deleted AND ended_at>created_at AND listened_ms>=1000
UNION ALL
SELECT created_by,'completion',id,coalesce(completed_at::timestamp AT TIME ZONE 'UTC',updated_at),id,NULL,NULL,NULL,
 jsonb_build_object('completed',reading_status::text='COMPLETED')
FROM books
UNION ALL
SELECT user_id,'goal',id,created_at,NULL,NULL,NULL,NULL,
 jsonb_build_object('metric',CASE goal_type WHEN 'BOOKS_COMPLETED' THEN 'books' WHEN 'READING_MINUTES' THEN 'reading'
 WHEN 'PAGES_READ' THEN 'pages' ELSE 'listening' END,'target',target_value,'period',
 CASE period_type WHEN 'DAILY' THEN 'day' WHEN 'MONTHLY' THEN 'month' ELSE 'year' END)
FROM reading_goals WHERE is_active
UNION ALL
SELECT user_id,'progress',book_id,updated_at,book_id,NULL,NULL,NULL,
 jsonb_build_object('progress',greatest(0,least(100,overall_percentage)))
FROM canonical_reading_positions
UNION ALL
SELECT created_by,'status',id,updated_at,id,NULL,NULL,NULL,
 jsonb_build_object('status',CASE reading_status::text WHEN 'COMPLETED' THEN 'finished'
 WHEN 'CURRENTLY_READING' THEN 'reading' WHEN 'DNF' THEN 'abandoned' ELSE 'planned' END)
FROM books WHERE deleted_at IS NULL AND reading_status::text<>'DELETED'
UNION ALL
SELECT created_by,'rating',id,updated_at,id,NULL,NULL,NULL,
 jsonb_build_object('rating',rating_out_of_100/20.0)
FROM books WHERE rating_out_of_100 IS NOT NULL AND deleted_at IS NULL;
CREATE INDEX dl_page_time ON page_read_events(user_id,book_id,observed_at);

CREATE FUNCTION dl_enqueue() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE u uuid; i uuid; k text; t timestamptz; gone boolean := TG_OP='DELETE';
BEGIN
 IF TG_TABLE_NAME='activity_sessions' THEN
  u:=coalesce(NEW.user_id,OLD.user_id); i:=coalesce(NEW.event_id,OLD.event_id);
  k:=lower(coalesce(NEW.kind,OLD.kind)); t:=coalesce(NEW.started_at,OLD.started_at);
 ELSIF TG_TABLE_NAME='local_audio_journal' THEN
  IF coalesce(NEW.kind,OLD.kind)<>'session' THEN RETURN NULL; END IF;
  u:=coalesce(NEW.user_id,OLD.user_id); i:=coalesce(NEW.entry_id,OLD.entry_id);
  k:='audio'; t:=coalesce(NEW.created_at,OLD.created_at);
  gone:=gone OR NEW.deleted;
  IF NOT gone AND (NEW.ended_at IS NULL OR NEW.listened_ms IS NULL OR NEW.listened_ms<1000) THEN RETURN NULL; END IF;
 ELSIF TG_TABLE_NAME='canonical_reading_positions' THEN
  u:=NEW.user_id; i:=NEW.book_id; k:='progress'; t:=NEW.updated_at;
 ELSIF TG_TABLE_NAME='books' AND TG_ARGV[0] IN ('status','rating') THEN
  u:=NEW.created_by; i:=NEW.id; k:=TG_ARGV[0]; t:=NEW.updated_at;
  IF k='rating' AND NEW.rating_out_of_100 IS NULL THEN RETURN NULL; END IF;
 ELSIF TG_TABLE_NAME='books' THEN
  IF NEW.reading_status::text<>'COMPLETED' AND (TG_OP='INSERT' OR OLD.reading_status::text<>'COMPLETED') THEN RETURN NULL; END IF;
  u:=NEW.created_by; i:=NEW.id; k:='completion'; t:=NEW.updated_at;
 ELSE
  u:=NEW.user_id; i:=NEW.id; k:='goal'; t:=NEW.created_at;
 END IF;
 IF NOT EXISTS(SELECT 1 FROM dear_life_link WHERE account=u AND state='active') THEN RETURN NULL; END IF;
 INSERT INTO dear_life_outbox AS q(account,kind,rid,occurred,removed)
 VALUES(u,k,i,t,gone)
 ON CONFLICT(account,kind,rid) DO UPDATE SET revision=q.revision+1, eid=gen_random_uuid(),
 created=clock_timestamp(), occurred=t, removed=gone, state='pending', attempts=0,next_at=now(),digest=NULL,error=NULL;
 RETURN NULL;
END $$;
CREATE TRIGGER dl_session AFTER INSERT OR UPDATE OR DELETE ON activity_sessions FOR EACH ROW EXECUTE FUNCTION dl_enqueue();
CREATE TRIGGER dl_audio AFTER INSERT OR UPDATE OR DELETE ON local_audio_journal FOR EACH ROW EXECUTE FUNCTION dl_enqueue();
CREATE TRIGGER dl_completion AFTER INSERT OR UPDATE OF reading_status,completed_at ON books FOR EACH ROW EXECUTE FUNCTION dl_enqueue('completion');
CREATE TRIGGER dl_status AFTER INSERT OR UPDATE OF reading_status ON books FOR EACH ROW EXECUTE FUNCTION dl_enqueue('status');
CREATE TRIGGER dl_rating AFTER INSERT OR UPDATE OF rating_out_of_100 ON books FOR EACH ROW EXECUTE FUNCTION dl_enqueue('rating');
CREATE TRIGGER dl_progress AFTER INSERT OR UPDATE OF overall_percentage ON canonical_reading_positions FOR EACH ROW EXECUTE FUNCTION dl_enqueue();
CREATE TRIGGER dl_goal AFTER INSERT OR UPDATE ON reading_goals FOR EACH ROW EXECUTE FUNCTION dl_enqueue();

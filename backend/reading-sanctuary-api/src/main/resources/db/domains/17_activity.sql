-- Domain 17: booklynn_activity
CREATE TABLE IF NOT EXISTS activity_sessions (
    user_id uuid NOT NULL,
    event_id uuid NOT NULL,
    book_id uuid NOT NULL,
    kind varchar(10) NOT NULL CHECK (kind IN ('READING', 'LISTENING')),
    started_at timestamptz NOT NULL,
    ended_at timestamptz NOT NULL CHECK (ended_at > started_at),
    duration_seconds integer NOT NULL CHECK (duration_seconds BETWEEN 1 AND 86400),
    activity_date date NOT NULL,
    PRIMARY KEY (user_id, event_id)
);
CREATE INDEX IF NOT EXISTS activity_sessions_user_date ON activity_sessions(user_id, activity_date);

CREATE TABLE IF NOT EXISTS reading_activity_sessions (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL,
    book_id uuid,
    book_file_id uuid,
    activity_type varchar(20) NOT NULL,
    started_at timestamptz NOT NULL,
    ended_at timestamptz,
    last_heartbeat_at timestamptz NOT NULL,
    duration_seconds integer NOT NULL DEFAULT 0,
    start_progress double precision,
    end_progress double precision,
    pages_advanced integer NOT NULL DEFAULT 0,
    is_active boolean NOT NULL DEFAULT true,
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS page_read_events (
    user_id uuid NOT NULL,
    event_id uuid NOT NULL,
    book_id uuid NOT NULL,
    file_id uuid NOT NULL,
    location varchar(512) NOT NULL,
    format varchar(4) NOT NULL CHECK (format IN ('PDF', 'EPUB')),
    observed_at timestamptz NOT NULL,
    activity_date date NOT NULL,
    active_seconds integer NOT NULL CHECK (active_seconds BETWEEN 5 AND 86400),
    PRIMARY KEY (user_id, event_id),
    UNIQUE (user_id, activity_date, book_id, file_id, location)
);

CREATE TABLE IF NOT EXISTS chapter_completions (
    user_id uuid NOT NULL,
    event_id uuid NOT NULL,
    audiobook_id uuid NOT NULL,
    chapter_id uuid NOT NULL,
    completed_at timestamptz NOT NULL,
    activity_date date NOT NULL,
    coverage_percent integer NOT NULL CHECK (coverage_percent BETWEEN 90 AND 100),
    PRIMARY KEY (user_id, event_id),
    UNIQUE (user_id, activity_date, audiobook_id, chapter_id)
);

CREATE OR REPLACE VIEW daily_activity_summary AS
SELECT user_id, activity_date,
       SUM(pages_read) AS pages_read,
       SUM(epub_locations) AS epub_locations,
       SUM(chapters_listened) AS chapters_listened,
       SUM(reading_seconds) AS reading_seconds,
       SUM(listening_seconds) AS listening_seconds
FROM (
    SELECT user_id, activity_date,
           COUNT(*) FILTER (WHERE format = 'PDF') AS pages_read,
           COUNT(*) FILTER (WHERE format = 'EPUB') AS epub_locations,
           0 AS chapters_listened, 0 AS reading_seconds, 0 AS listening_seconds
    FROM page_read_events GROUP BY user_id, activity_date
    UNION ALL
    SELECT user_id, activity_date, 0, 0, COUNT(*), 0, 0
    FROM chapter_completions GROUP BY user_id, activity_date
    UNION ALL
    SELECT user_id, activity_date, 0, 0, 0,
           COALESCE(SUM(duration_seconds) FILTER (WHERE kind = 'READING'), 0),
           COALESCE(SUM(duration_seconds) FILTER (WHERE kind = 'LISTENING'), 0)
    FROM activity_sessions GROUP BY user_id, activity_date
) events GROUP BY user_id, activity_date;

CREATE TABLE IF NOT EXISTS ai_generation_jobs (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL,
    book_id uuid,
    review_id uuid,
    job_type varchar(40) NOT NULL,
    idempotency_key varchar(120) NOT NULL,
    status varchar(32) NOT NULL,
    error_message text,
    result_json jsonb,
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (user_id, idempotency_key)
);

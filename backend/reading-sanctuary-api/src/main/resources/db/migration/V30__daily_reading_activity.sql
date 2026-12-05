CREATE TABLE activity_sessions (
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    event_id UUID NOT NULL,
    book_id UUID NOT NULL,
    kind VARCHAR(10) NOT NULL CHECK (kind IN ('READING', 'LISTENING')),
    started_at TIMESTAMPTZ NOT NULL,
    ended_at TIMESTAMPTZ NOT NULL CHECK (ended_at > started_at),
    duration_seconds INTEGER NOT NULL CHECK (duration_seconds BETWEEN 1 AND 86400),
    activity_date DATE NOT NULL,
    PRIMARY KEY (user_id, event_id)
);

CREATE TABLE page_read_events (
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    event_id UUID NOT NULL,
    book_id UUID NOT NULL,
    file_id UUID NOT NULL,
    location VARCHAR(512) NOT NULL,
    format VARCHAR(4) NOT NULL CHECK (format IN ('PDF', 'EPUB')),
    observed_at TIMESTAMPTZ NOT NULL,
    activity_date DATE NOT NULL,
    active_seconds INTEGER NOT NULL CHECK (active_seconds BETWEEN 5 AND 86400),
    PRIMARY KEY (user_id, event_id),
    UNIQUE (user_id, activity_date, book_id, file_id, location)
);

CREATE TABLE chapter_completions (
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    event_id UUID NOT NULL,
    audiobook_id UUID NOT NULL,
    chapter_id UUID NOT NULL,
    completed_at TIMESTAMPTZ NOT NULL,
    activity_date DATE NOT NULL,
    coverage_percent INTEGER NOT NULL CHECK (coverage_percent BETWEEN 90 AND 100),
    PRIMARY KEY (user_id, event_id),
    UNIQUE (user_id, activity_date, audiobook_id, chapter_id)
);

CREATE INDEX activity_sessions_user_date ON activity_sessions(user_id, activity_date);

CREATE VIEW daily_activity_summary AS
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

-- Domain 13: booklynn_audiobook_progress
CREATE TABLE IF NOT EXISTS audiobook_progress (
    audiobook_id uuid PRIMARY KEY,
    user_id uuid NOT NULL,
    current_track_id uuid,
    track_index integer DEFAULT 0,
    position_ms bigint DEFAULT 0,
    total_duration_ms bigint DEFAULT 0,
    playback_speed numeric(3,2) DEFAULT 1.00,
    completed boolean DEFAULT false,
    last_listened_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS audiobook_playback_positions (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    book_id uuid NOT NULL,
    book_file_id uuid NOT NULL,
    position_ms bigint NOT NULL DEFAULT 0,
    duration_ms bigint NOT NULL DEFAULT 0,
    playback_speed numeric(3,2) NOT NULL DEFAULT 1.00,
    is_completed boolean NOT NULL DEFAULT false,
    updated_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS audiobook_listening_sessions (
    id uuid PRIMARY KEY,
    audiobook_id uuid NOT NULL,
    user_id uuid NOT NULL,
    started_at timestamptz NOT NULL,
    ended_at timestamptz NOT NULL,
    actual_listening_ms bigint DEFAULT 0
);

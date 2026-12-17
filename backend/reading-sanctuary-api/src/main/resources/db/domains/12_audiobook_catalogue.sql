-- Domain 12: booklynn_audiobook_catalogue
CREATE TABLE IF NOT EXISTS audiobooks (
    id uuid PRIMARY KEY,
    user_id uuid NOT NULL,
    title varchar(500) NOT NULL,
    author varchar(300),
    narrator varchar(300),
    description text,
    cover_path text,
    folder_path text,
    total_duration_ms bigint DEFAULT 0,
    total_tracks integer DEFAULT 1,
    status varchar(30) NOT NULL DEFAULT 'notStarted',
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS audiobook_tracks (
    id uuid PRIMARY KEY,
    audiobook_id uuid NOT NULL REFERENCES audiobooks(id) ON DELETE CASCADE,
    file_name varchar(500) NOT NULL,
    track_order integer NOT NULL,
    duration_ms bigint DEFAULT 0,
    format varchar(20) NOT NULL,
    chapter_title varchar(300),
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS ai_multivoice_cast (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL,
    book_id uuid NOT NULL,
    series_name varchar(255),
    character_name varchar(160) NOT NULL,
    role_type varchar(32) NOT NULL DEFAULT 'CHARACTER',
    provider varchar(32) NOT NULL DEFAULT 'ELEVENLABS',
    voice_id varchar(128) NOT NULL,
    voice_name varchar(160),
    accent varchar(64),
    gender varchar(32),
    pitch double precision DEFAULT 1.0,
    speed double precision DEFAULT 1.0,
    expressiveness double precision DEFAULT 0.65,
    narration_style varchar(32) NOT NULL DEFAULT 'EXPRESSIVE',
    reuse_in_series boolean NOT NULL DEFAULT true,
    updated_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (user_id, book_id, character_name)
);

CREATE TABLE IF NOT EXISTS ai_multivoice_segments (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL,
    book_id uuid NOT NULL,
    chapter_index integer NOT NULL DEFAULT 0,
    segment_index integer NOT NULL,
    character_name varchar(160) NOT NULL,
    emotion varchar(40) NOT NULL DEFAULT 'NEUTRAL',
    text_content text NOT NULL,
    text_sha256 varchar(64) NOT NULL,
    voice_id varchar(128) NOT NULL,
    storage_key varchar(500),
    duration_ms bigint DEFAULT 0,
    word_timings_json jsonb NOT NULL DEFAULT '[]'::jsonb,
    status varchar(32) NOT NULL DEFAULT 'PENDING',
    cost_characters integer NOT NULL DEFAULT 0,
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (book_id, chapter_index, segment_index, text_sha256, voice_id)
);

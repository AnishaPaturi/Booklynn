-- Domain 14: booklynn_voice_notes
CREATE TABLE IF NOT EXISTS voice_notes (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL,
    book_id uuid NOT NULL,
    book_file_id uuid,
    reading_cycle_id uuid,
    title varchar(200) NOT NULL,
    chapter_title varchar(300),
    location_type varchar(20),
    location_value text,
    page_number integer,
    duration_ms bigint NOT NULL DEFAULT 0,
    mime_type varchar(100) NOT NULL,
    byte_size bigint NOT NULL DEFAULT 0,
    storage_key varchar(500) NOT NULL,
    transcript text,
    transcript_status varchar(30) NOT NULL DEFAULT 'NONE',
    client_id uuid,
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_voice_notes_user_book ON voice_notes(user_id, book_id, created_at DESC);

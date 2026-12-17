-- Domain 06: booklynn_reading_progress
CREATE TABLE IF NOT EXISTS book_reading_positions (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    book_id uuid NOT NULL,
    book_file_id uuid,
    location_type varchar(20) NOT NULL,
    location_value text NOT NULL,
    page_number integer,
    total_pages integer,
    progress_percentage numeric(5,2) NOT NULL DEFAULT 0,
    updated_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    chapter_title varchar(300),
    chapter_index integer,
    snippet text
);

CREATE TABLE IF NOT EXISTS reading_progress (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL,
    book_file_id uuid NOT NULL,
    format varchar(20) NOT NULL,
    current_page integer,
    total_pages integer,
    chapter_href text,
    epub_cfi text,
    audio_position_ms bigint,
    audio_duration_ms bigint,
    progress_percentage numeric(6,3) NOT NULL DEFAULT 0,
    position_data jsonb NOT NULL DEFAULT '{}'::jsonb,
    last_opened_at timestamptz,
    client_updated_at timestamptz,
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS tts_playback_positions (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    book_id uuid NOT NULL,
    book_file_id uuid NOT NULL,
    chapter_index integer NOT NULL DEFAULT 0,
    chunk_index integer NOT NULL DEFAULT 0,
    character_offset integer NOT NULL DEFAULT 0,
    progress_percentage numeric(5,2) NOT NULL DEFAULT 0,
    updated_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    pdf_page_number integer,
    pdf_chunk_index integer,
    pdf_character_offset integer,
    pdf_progress_percentage numeric(5,2),
    pdf_updated_at timestamptz
);

CREATE TABLE IF NOT EXISTS canonical_reading_positions (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL,
    book_id uuid NOT NULL,
    edition_id varchar(120),
    reading_session_id uuid,
    chapter_id varchar(200),
    chapter_index integer DEFAULT 0,
    paragraph_id varchar(200),
    sentence_id varchar(200),
    word_offset integer DEFAULT 0,
    text_anchor text,
    pdf_page integer,
    pdf_coords_json jsonb,
    epub_cfi text,
    audio_timestamp_ms bigint DEFAULT 0,
    tts_segment_id varchar(160),
    multivoice_segment_id varchar(160),
    overall_percentage numeric(6,3) NOT NULL DEFAULT 0,
    furthest_percentage numeric(6,3) NOT NULL DEFAULT 0,
    last_active_mode varchar(32) NOT NULL DEFAULT 'EPUB',
    device_id varchar(128),
    alignment_confidence numeric(4,3) NOT NULL DEFAULT 1.000,
    compatibility_status varchar(32) NOT NULL DEFAULT 'ALIGNED',
    version bigint NOT NULL DEFAULT 1,
    updated_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (user_id, book_id)
);

CREATE TABLE IF NOT EXISTS edition_alignment_maps (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    book_id uuid NOT NULL,
    source_format varchar(32) NOT NULL,
    target_format varchar(32) NOT NULL,
    alignment_status varchar(32) NOT NULL DEFAULT 'READY',
    confidence numeric(4,3) NOT NULL DEFAULT 1.000,
    anchors_json jsonb NOT NULL DEFAULT '[]'::jsonb,
    manual_offset_ms bigint DEFAULT 0,
    updated_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (book_id, source_format, target_format)
);

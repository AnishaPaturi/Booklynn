-- V41: Phase D reading experience, centralized journal, voice notes, reader preferences, reading sessions, AI jobs, and illustrated book reviews

-- 1. Preserve bookmarks, highlights, annotations, and reading positions even if an offline/attached ebook file is removed
ALTER TABLE bookmarks ALTER COLUMN book_file_id DROP NOT NULL;
ALTER TABLE bookmarks DROP CONSTRAINT IF EXISTS fk_bookmarks_file;
ALTER TABLE bookmarks ADD CONSTRAINT fk_bookmarks_file
    FOREIGN KEY (book_file_id) REFERENCES book_files(id) ON DELETE SET NULL;
ALTER TABLE bookmarks ADD COLUMN IF NOT EXISTS chapter_title VARCHAR(300);
ALTER TABLE bookmarks ADD COLUMN IF NOT EXISTS chapter_index INTEGER;
ALTER TABLE bookmarks ADD COLUMN IF NOT EXISTS reading_cycle_id UUID;
ALTER TABLE bookmarks ADD COLUMN IF NOT EXISTS reading_session_id UUID;
ALTER TABLE bookmarks ADD COLUMN IF NOT EXISTS client_id UUID;
ALTER TABLE bookmarks DROP CONSTRAINT IF EXISTS chk_bookmark_location_type;
ALTER TABLE bookmarks ADD CONSTRAINT chk_bookmark_location_type
    CHECK (location_type IN ('PDF_PAGE', 'EPUB_CFI', 'DOCX_ANCHOR', 'PHYSICAL_PAGE', 'TXT_OFFSET'));
CREATE UNIQUE INDEX IF NOT EXISTS uq_bookmarks_book_client
    ON bookmarks(book_id, client_id) WHERE client_id IS NOT NULL;

ALTER TABLE book_highlights ALTER COLUMN book_file_id DROP NOT NULL;
ALTER TABLE book_highlights DROP CONSTRAINT IF EXISTS fk_highlights_file;
ALTER TABLE book_highlights ADD CONSTRAINT fk_highlights_file
    FOREIGN KEY (book_file_id) REFERENCES book_files(id) ON DELETE SET NULL;
ALTER TABLE book_highlights DROP CONSTRAINT IF EXISTS chk_highlight_color;
ALTER TABLE book_highlights ADD CONSTRAINT chk_highlight_color
    CHECK (color IN ('YELLOW', 'GREEN', 'BLUE', 'PINK', 'PURPLE', 'ORANGE', 'ROSE', 'SAGE', 'LAVENDER', 'PEACH'));
ALTER TABLE book_highlights DROP CONSTRAINT IF EXISTS chk_highlight_location_type;
ALTER TABLE book_highlights ADD CONSTRAINT chk_highlight_location_type
    CHECK (location_type IN ('PDF_PAGE', 'EPUB_CFI', 'DOCX_ANCHOR', 'PHYSICAL_PAGE', 'TXT_OFFSET'));
ALTER TABLE book_highlights ADD COLUMN IF NOT EXISTS chapter_title VARCHAR(300);
ALTER TABLE book_highlights ADD COLUMN IF NOT EXISTS chapter_index INTEGER;
ALTER TABLE book_highlights ADD COLUMN IF NOT EXISTS custom_label VARCHAR(120);
ALTER TABLE book_highlights ADD COLUMN IF NOT EXISTS is_favorite_quote BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE book_highlights ADD COLUMN IF NOT EXISTS reading_cycle_id UUID;
ALTER TABLE book_highlights ADD COLUMN IF NOT EXISTS client_id UUID;
CREATE UNIQUE INDEX IF NOT EXISTS uq_highlights_book_client
    ON book_highlights(book_id, client_id) WHERE client_id IS NOT NULL;

ALTER TABLE annotations ALTER COLUMN book_file_id DROP NOT NULL;
ALTER TABLE annotations DROP CONSTRAINT IF EXISTS fk_annotations_book_file;
ALTER TABLE annotations ADD CONSTRAINT fk_annotations_book_file
    FOREIGN KEY (book_file_id) REFERENCES book_files(id) ON DELETE SET NULL;
ALTER TABLE annotations ADD COLUMN IF NOT EXISTS chapter_title VARCHAR(300);
ALTER TABLE annotations ADD COLUMN IF NOT EXISTS chapter_index INTEGER;
ALTER TABLE annotations ADD COLUMN IF NOT EXISTS tags_json TEXT NOT NULL DEFAULT '[]';
ALTER TABLE annotations ADD COLUMN IF NOT EXISTS reading_cycle_id UUID;
ALTER TABLE annotations ADD COLUMN IF NOT EXISTS client_id UUID;
CREATE UNIQUE INDEX IF NOT EXISTS uq_annotations_user_client
    ON annotations(user_id, client_id) WHERE client_id IS NOT NULL;

ALTER TABLE book_notes ADD COLUMN IF NOT EXISTS note_category VARCHAR(50) NOT NULL DEFAULT 'REFLECTION';
ALTER TABLE book_notes ADD COLUMN IF NOT EXISTS chapter_title VARCHAR(300);
ALTER TABLE book_notes ADD COLUMN IF NOT EXISTS chapter_index INTEGER;
ALTER TABLE book_notes ADD COLUMN IF NOT EXISTS tags_json TEXT NOT NULL DEFAULT '[]';
ALTER TABLE book_notes ADD COLUMN IF NOT EXISTS is_ai_generated BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE book_notes ADD COLUMN IF NOT EXISTS reading_cycle_id UUID;
ALTER TABLE book_notes ADD COLUMN IF NOT EXISTS client_id UUID;
CREATE UNIQUE INDEX IF NOT EXISTS uq_book_notes_book_client
    ON book_notes(book_id, client_id) WHERE client_id IS NOT NULL;

ALTER TABLE book_reading_positions ALTER COLUMN book_file_id DROP NOT NULL;
ALTER TABLE book_reading_positions DROP CONSTRAINT IF EXISTS fk_reader_position_file;
ALTER TABLE book_reading_positions ADD CONSTRAINT fk_reader_position_file
    FOREIGN KEY (book_file_id) REFERENCES book_files(id) ON DELETE SET NULL;
ALTER TABLE book_reading_positions DROP CONSTRAINT IF EXISTS chk_reader_position_type;
ALTER TABLE book_reading_positions ADD CONSTRAINT chk_reader_position_type
    CHECK (location_type IN ('PDF_PAGE', 'EPUB_CFI', 'DOCX_ANCHOR', 'PHYSICAL_PAGE', 'TXT_OFFSET'));
ALTER TABLE book_reading_positions ADD COLUMN IF NOT EXISTS chapter_title VARCHAR(300);
ALTER TABLE book_reading_positions ADD COLUMN IF NOT EXISTS chapter_index INTEGER;
ALTER TABLE book_reading_positions ADD COLUMN IF NOT EXISTS snippet TEXT;

-- 2. Voice notes
CREATE TABLE IF NOT EXISTS voice_notes (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    book_id UUID NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    book_file_id UUID REFERENCES book_files(id) ON DELETE SET NULL,
    reading_cycle_id UUID,
    title VARCHAR(200) NOT NULL,
    chapter_title VARCHAR(300),
    location_type VARCHAR(20),
    location_value TEXT,
    page_number INTEGER,
    duration_ms BIGINT NOT NULL DEFAULT 0,
    mime_type VARCHAR(100) NOT NULL,
    byte_size BIGINT NOT NULL DEFAULT 0,
    storage_key VARCHAR(500) NOT NULL,
    transcript TEXT,
    transcript_status VARCHAR(30) NOT NULL DEFAULT 'NONE',
    client_id UUID,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_voice_notes_user_book ON voice_notes(user_id, book_id, created_at DESC);
CREATE UNIQUE INDEX IF NOT EXISTS uq_voice_notes_user_client ON voice_notes(user_id, client_id) WHERE client_id IS NOT NULL;

-- 3. Reader & immersive environment preferences (global + per-book overrides)
CREATE TABLE IF NOT EXISTS reader_preferences (
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    scope_key VARCHAR(64) NOT NULL,
    preferences_json JSONB NOT NULL,
    revision BIGINT NOT NULL DEFAULT 1,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (user_id, scope_key)
);

-- 4. Rich reading sessions (automatic reader + manual physical-book logs)
CREATE TABLE IF NOT EXISTS reading_sessions_detail (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    book_id UUID NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    book_file_id UUID REFERENCES book_files(id) ON DELETE SET NULL,
    reading_cycle_id UUID,
    reading_format VARCHAR(30) NOT NULL,
    started_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    ended_at TIMESTAMPTZ,
    last_active_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    active_seconds INTEGER NOT NULL DEFAULT 0,
    paused_seconds INTEGER NOT NULL DEFAULT 0,
    pause_periods_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    start_location TEXT,
    end_location TEXT,
    start_chapter VARCHAR(300),
    end_chapter VARCHAR(300),
    start_progress NUMERIC(6,3) NOT NULL DEFAULT 0,
    end_progress NUMERIC(6,3) NOT NULL DEFAULT 0,
    pages_read INTEGER NOT NULL DEFAULT 0,
    chapters_completed INTEGER NOT NULL DEFAULT 0,
    device_info VARCHAR(200),
    session_status VARCHAR(20) NOT NULL DEFAULT 'ACTIVE',
    is_manual BOOLEAN NOT NULL DEFAULT FALSE,
    note TEXT,
    client_id UUID,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_reading_sessions_detail_user_book
    ON reading_sessions_detail(user_id, book_id, started_at DESC);
CREATE UNIQUE INDEX IF NOT EXISTS uq_reading_sessions_detail_client
    ON reading_sessions_detail(user_id, client_id) WHERE client_id IS NOT NULL;

-- 5. AI-illustrated book review pages & version history
CREATE TABLE IF NOT EXISTS illustrated_reviews (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    book_id UUID NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    reading_cycle_id UUID,
    source_scope VARCHAR(30) NOT NULL DEFAULT 'CURRENT_SESSION',
    title_heading VARCHAR(160) NOT NULL DEFAULT 'BOOK REVIEW',
    rating_stars NUMERIC(3,1),
    recommendation_verdict VARCHAR(120),
    document_json JSONB NOT NULL,
    design_json JSONB NOT NULL,
    source_entry_ids JSONB NOT NULL DEFAULT '[]'::jsonb,
    ai_provenance JSONB NOT NULL DEFAULT '{}'::jsonb,
    generation_status VARCHAR(32) NOT NULL DEFAULT 'MANUAL_DRAFT',
    privacy_settings JSONB NOT NULL DEFAULT '{}'::jsonb,
    version INTEGER NOT NULL DEFAULT 1,
    is_deleted BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_illustrated_reviews_user_book
    ON illustrated_reviews(user_id, book_id, updated_at DESC);

CREATE TABLE IF NOT EXISTS illustrated_review_versions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    review_id UUID NOT NULL REFERENCES illustrated_reviews(id) ON DELETE CASCADE,
    version INTEGER NOT NULL,
    document_json JSONB NOT NULL,
    design_json JSONB NOT NULL,
    change_summary VARCHAR(300),
    edited_by VARCHAR(32) NOT NULL DEFAULT 'USER',
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (review_id, version)
);

-- 6. AI generation job tracking & deduplication
CREATE TABLE IF NOT EXISTS ai_generation_jobs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    book_id UUID REFERENCES books(id) ON DELETE CASCADE,
    review_id UUID REFERENCES illustrated_reviews(id) ON DELETE SET NULL,
    job_type VARCHAR(40) NOT NULL,
    idempotency_key VARCHAR(120) NOT NULL,
    status VARCHAR(32) NOT NULL,
    error_message TEXT,
    result_json JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (user_id, idempotency_key)
);

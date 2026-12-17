-- V43: Canonical 5-mode reading sync, 24-step onboarding, series detection, AI multi-voice, R02 spine jobs, 3D figurines, persistent uploads & folder scans, user settings profiles

-- 1. Expand 24-step onboarding constraint on reader_setup
ALTER TABLE reader_setup DROP CONSTRAINT IF EXISTS reader_setup_step_check;
ALTER TABLE reader_setup ADD CONSTRAINT reader_setup_step_check CHECK (step BETWEEN 1 AND 24);

-- 2. Extend users with bio, avatar & frame preferences
ALTER TABLE users ADD COLUMN IF NOT EXISTS username VARCHAR(32);
ALTER TABLE users ADD COLUMN IF NOT EXISTS bio TEXT;
ALTER TABLE users ADD COLUMN IF NOT EXISTS avatar_id VARCHAR(64);
ALTER TABLE users ADD COLUMN IF NOT EXISTS avatar_frame VARCHAR(64);
ALTER TABLE users ADD COLUMN IF NOT EXISTS timezone VARCHAR(64) DEFAULT 'UTC';

-- 3. Automatic series identification & followed series/authors
CREATE TABLE IF NOT EXISTS book_series_metadata (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    series_name VARCHAR(255) NOT NULL,
    normalized_name VARCHAR(255) NOT NULL,
    primary_author VARCHAR(255),
    description TEXT,
    total_planned_books INTEGER,
    status VARCHAR(32) NOT NULL DEFAULT 'ONGOING',
    source_provider VARCHAR(64),
    verified BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (normalized_name, primary_author)
);

CREATE TABLE IF NOT EXISTS book_series_entries (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    series_id UUID NOT NULL REFERENCES book_series_metadata(id) ON DELETE CASCADE,
    book_id UUID REFERENCES books(id) ON DELETE SET NULL,
    external_key VARCHAR(160),
    title VARCHAR(500) NOT NULL,
    author VARCHAR(255),
    isbn VARCHAR(32),
    entry_type VARCHAR(32) NOT NULL DEFAULT 'MAIN',
    series_position NUMERIC(6,2),
    publication_order INTEGER,
    recommended_order INTEGER,
    chronological_order INTEGER,
    publication_date DATE,
    cover_url TEXT,
    is_upcoming BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (series_id, title, entry_type)
);
CREATE INDEX IF NOT EXISTS idx_series_entries_series ON book_series_entries(series_id, publication_order);

CREATE TABLE IF NOT EXISTS followed_series_authors (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    follow_type VARCHAR(20) NOT NULL CHECK (follow_type IN ('SERIES', 'AUTHOR')),
    target_key VARCHAR(255) NOT NULL,
    display_name VARCHAR(255) NOT NULL,
    notify_releases BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (user_id, follow_type, target_key)
);

-- 4. R02 Edition-specific spine acquisition tracking
CREATE TABLE IF NOT EXISTS spine_acquisition_jobs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    book_id UUID NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    stage VARCHAR(20) NOT NULL CHECK (stage IN ('STAGE_A_AUTO', 'STAGE_B_PHOTO', 'STAGE_C_IMAGE', 'STAGE_D_DESIGNED')),
    status VARCHAR(32) NOT NULL DEFAULT 'PENDING',
    edition_verified BOOLEAN NOT NULL DEFAULT FALSE,
    source_label VARCHAR(120),
    confidence NUMERIC(4,3) DEFAULT 0,
    is_designed_fallback BOOLEAN NOT NULL DEFAULT FALSE,
    diagnostics_json JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_spine_jobs_book ON spine_acquisition_jobs(book_id, updated_at DESC);

-- 5. Bookshelf decorations & genuine 3D personalized figurines + version history
CREATE TABLE IF NOT EXISTS shelf_decorations (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    shelf_id UUID REFERENCES bookshelves(id) ON DELETE CASCADE,
    tier_index INTEGER NOT NULL DEFAULT 0,
    decoration_key VARCHAR(80) NOT NULL,
    display_name VARCHAR(120) NOT NULL,
    is_3d BOOLEAN NOT NULL DEFAULT FALSE,
    position_x DOUBLE PRECISION NOT NULL DEFAULT 0,
    position_y DOUBLE PRECISION NOT NULL DEFAULT 0,
    scale DOUBLE PRECISION NOT NULL DEFAULT 1.0,
    rotation_deg DOUBLE PRECISION NOT NULL DEFAULT 0,
    appearance_json JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_shelf_decorations_shelf ON shelf_decorations(user_id, shelf_id);

CREATE TABLE IF NOT EXISTS figurine_profiles (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    shelf_id UUID REFERENCES bookshelves(id) ON DELETE SET NULL,
    character_name VARCHAR(160) NOT NULL,
    book_title VARCHAR(300),
    author_name VARCHAR(255),
    series_name VARCHAR(255),
    appearance_description TEXT,
    tier_index INTEGER NOT NULL DEFAULT 0,
    position_x DOUBLE PRECISION NOT NULL DEFAULT 0,
    pose VARCHAR(64) NOT NULL DEFAULT 'STANDING',
    scale DOUBLE PRECISION NOT NULL DEFAULT 1.0,
    rotation_deg DOUBLE PRECISION NOT NULL DEFAULT 0,
    rig_config_json JSONB NOT NULL DEFAULT '{}'::jsonb,
    current_version INTEGER NOT NULL DEFAULT 1,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_figurines_user ON figurine_profiles(user_id, updated_at DESC);

CREATE TABLE IF NOT EXISTS figurine_versions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    figurine_id UUID NOT NULL REFERENCES figurine_profiles(id) ON DELETE CASCADE,
    version INTEGER NOT NULL,
    instruction_text TEXT,
    rig_config_json JSONB NOT NULL,
    pose VARCHAR(64) NOT NULL,
    tier_index INTEGER NOT NULL DEFAULT 0,
    position_x DOUBLE PRECISION NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (figurine_id, version)
);

-- 6. Canonical 5-mode reading position & alignment confidence
CREATE TABLE IF NOT EXISTS canonical_reading_positions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    book_id UUID NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    edition_id VARCHAR(120),
    reading_session_id UUID,
    chapter_id VARCHAR(200),
    chapter_index INTEGER DEFAULT 0,
    paragraph_id VARCHAR(200),
    sentence_id VARCHAR(200),
    word_offset INTEGER DEFAULT 0,
    text_anchor TEXT,
    pdf_page INTEGER,
    pdf_coords_json JSONB,
    epub_cfi TEXT,
    audio_timestamp_ms BIGINT DEFAULT 0,
    tts_segment_id VARCHAR(160),
    multivoice_segment_id VARCHAR(160),
    overall_percentage NUMERIC(6,3) NOT NULL DEFAULT 0,
    furthest_percentage NUMERIC(6,3) NOT NULL DEFAULT 0,
    last_active_mode VARCHAR(32) NOT NULL DEFAULT 'EPUB',
    device_id VARCHAR(128),
    alignment_confidence NUMERIC(4,3) NOT NULL DEFAULT 1.000,
    compatibility_status VARCHAR(32) NOT NULL DEFAULT 'ALIGNED',
    version BIGINT NOT NULL DEFAULT 1,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (user_id, book_id)
);

CREATE TABLE IF NOT EXISTS edition_alignment_maps (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    book_id UUID NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    source_format VARCHAR(32) NOT NULL,
    target_format VARCHAR(32) NOT NULL,
    alignment_status VARCHAR(32) NOT NULL DEFAULT 'READY',
    confidence NUMERIC(4,3) NOT NULL DEFAULT 1.000,
    anchors_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    manual_offset_ms BIGINT DEFAULT 0,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (book_id, source_format, target_format)
);

-- 7. Persistent upload chunks, import jobs, and folder scan jobs
CREATE TABLE IF NOT EXISTS upload_chunk_sessions (
    upload_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    book_id UUID,
    file_name VARCHAR(500) NOT NULL,
    file_format VARCHAR(16) NOT NULL,
    total_size_bytes BIGINT NOT NULL,
    chunk_size_bytes INTEGER NOT NULL,
    total_chunks INTEGER NOT NULL,
    received_chunks INTEGER NOT NULL DEFAULT 0,
    sha256_checksum VARCHAR(128),
    temp_dir VARCHAR(600),
    storage_key VARCHAR(600),
    status VARCHAR(32) NOT NULL DEFAULT 'ACTIVE',
    error_message TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    expires_at TIMESTAMPTZ NOT NULL DEFAULT (CURRENT_TIMESTAMP + INTERVAL '7 days')
);
CREATE INDEX IF NOT EXISTS idx_upload_sessions_user ON upload_chunk_sessions(user_id, updated_at DESC);

CREATE TABLE IF NOT EXISTS folder_watch_configs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    folder_uri TEXT NOT NULL,
    display_name VARCHAR(255) NOT NULL,
    platform VARCHAR(32) NOT NULL,
    include_hidden BOOLEAN NOT NULL DEFAULT FALSE,
    auto_scan BOOLEAN NOT NULL DEFAULT FALSE,
    last_scanned_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (user_id, folder_uri)
);

CREATE TABLE IF NOT EXISTS scan_jobs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    folder_id UUID REFERENCES folder_watch_configs(id) ON DELETE SET NULL,
    status VARCHAR(32) NOT NULL DEFAULT 'PENDING',
    total_files INTEGER NOT NULL DEFAULT 0,
    processed_files INTEGER NOT NULL DEFAULT 0,
    imported_count INTEGER NOT NULL DEFAULT 0,
    duplicate_count INTEGER NOT NULL DEFAULT 0,
    unsupported_count INTEGER NOT NULL DEFAULT 0,
    failed_count INTEGER NOT NULL DEFAULT 0,
    results_json JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- 8. AI Multi-Voice Cast, Synthesized Audio Segments, Usage Ledger, Settings Profile
CREATE TABLE IF NOT EXISTS ai_multivoice_cast (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    book_id UUID NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    series_name VARCHAR(255),
    character_name VARCHAR(160) NOT NULL,
    role_type VARCHAR(32) NOT NULL DEFAULT 'CHARACTER',
    provider VARCHAR(32) NOT NULL DEFAULT 'ELEVENLABS',
    voice_id VARCHAR(128) NOT NULL,
    voice_name VARCHAR(160),
    accent VARCHAR(64),
    gender VARCHAR(32),
    pitch DOUBLE PRECISION DEFAULT 1.0,
    speed DOUBLE PRECISION DEFAULT 1.0,
    expressiveness DOUBLE PRECISION DEFAULT 0.65,
    narration_style VARCHAR(32) NOT NULL DEFAULT 'EXPRESSIVE',
    reuse_in_series BOOLEAN NOT NULL DEFAULT TRUE,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (user_id, book_id, character_name)
);

CREATE TABLE IF NOT EXISTS ai_multivoice_segments (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    book_id UUID NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    chapter_index INTEGER NOT NULL DEFAULT 0,
    segment_index INTEGER NOT NULL,
    character_name VARCHAR(160) NOT NULL,
    emotion VARCHAR(40) NOT NULL DEFAULT 'NEUTRAL',
    text_content TEXT NOT NULL,
    text_sha256 VARCHAR(64) NOT NULL,
    voice_id VARCHAR(128) NOT NULL,
    storage_key VARCHAR(500),
    duration_ms BIGINT DEFAULT 0,
    word_timings_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    status VARCHAR(32) NOT NULL DEFAULT 'PENDING',
    cost_characters INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (book_id, chapter_index, segment_index, text_sha256, voice_id)
);
CREATE INDEX IF NOT EXISTS idx_multivoice_seg_book ON ai_multivoice_segments(book_id, chapter_index, segment_index);

CREATE TABLE IF NOT EXISTS ai_usage_ledger (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    provider VARCHAR(32) NOT NULL,
    operation VARCHAR(64) NOT NULL,
    units_consumed INTEGER NOT NULL DEFAULT 0,
    estimated_cost_usd NUMERIC(10,6) NOT NULL DEFAULT 0,
    cache_hit BOOLEAN NOT NULL DEFAULT FALSE,
    metadata_json JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_ai_usage_user ON ai_usage_ledger(user_id, created_at DESC);

CREATE TABLE IF NOT EXISTS user_settings_profiles (
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    category VARCHAR(64) NOT NULL,
    settings_json JSONB NOT NULL DEFAULT '{}'::jsonb,
    revision BIGINT NOT NULL DEFAULT 1,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (user_id, category)
);

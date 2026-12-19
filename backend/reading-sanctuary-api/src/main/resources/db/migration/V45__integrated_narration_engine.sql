-- V45: Integrated Standard TTS and AI Multi-Voice narration engine.
-- Adds persistent document analysis, structured narration segments, voice cast,
-- user preferences, scientific pronunciation corrections and offline manifests.
-- Large audio files are never stored in PostgreSQL; only cache metadata and
-- references to the existing Booklynn-managed storage are kept here.

CREATE TABLE IF NOT EXISTS narration_documents (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    document_key VARCHAR(200) NOT NULL,
    book_id VARCHAR(200) NOT NULL,
    file_id VARCHAR(200) NOT NULL,
    document_type VARCHAR(48) NOT NULL DEFAULT 'UNKNOWN',
    narrative_style VARCHAR(48),
    analysis_source VARCHAR(32) NOT NULL DEFAULT 'DETERMINISTIC',
    analysis_status VARCHAR(32) NOT NULL DEFAULT 'PENDING',
    analysis_version INTEGER NOT NULL DEFAULT 1,
    chapter_count INTEGER NOT NULL DEFAULT 0,
    characters_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (user_id, book_id, file_id)
);
CREATE INDEX IF NOT EXISTS idx_narration_documents_key ON narration_documents(user_id, document_key);

CREATE TABLE IF NOT EXISTS narration_chapters (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    document_id UUID NOT NULL REFERENCES narration_documents(id) ON DELETE CASCADE,
    chapter_index INTEGER NOT NULL,
    chapter_id VARCHAR(160) NOT NULL,
    title VARCHAR(500),
    source_anchor VARCHAR(500),
    page_number INTEGER,
    source_sha256 VARCHAR(64),
    character_offset INTEGER NOT NULL DEFAULT 0,
    chunk_index INTEGER NOT NULL DEFAULT 0,
    analysis_status VARCHAR(32) NOT NULL DEFAULT 'PENDING',
    analysis_source VARCHAR(32) NOT NULL DEFAULT 'DETERMINISTIC',
    segments_total INTEGER NOT NULL DEFAULT 0,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (document_id, chapter_id, chunk_index)
);

CREATE TABLE IF NOT EXISTS narration_segments (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    document_id UUID NOT NULL REFERENCES narration_documents(id) ON DELETE CASCADE,
    segment_id VARCHAR(200) NOT NULL,
    chapter_index INTEGER NOT NULL DEFAULT 0,
    chapter_id VARCHAR(160) NOT NULL,
    page_number INTEGER,
    epub_anchor VARCHAR(500),
    start_offset INTEGER NOT NULL,
    end_offset INTEGER NOT NULL,
    text_content TEXT NOT NULL,
    speech_text TEXT NOT NULL,
    text_sha256 VARCHAR(64) NOT NULL,
    segment_type VARCHAR(40) NOT NULL DEFAULT 'NARRATION',
    speaker_id VARCHAR(120) NOT NULL DEFAULT 'narrator',
    speaker_name VARCHAR(160),
    speaker_gender VARCHAR(24),
    voice_id VARCHAR(160),
    narrative_perspective VARCHAR(32) NOT NULL DEFAULT 'THIRD_PERSON',
    delivery_style VARCHAR(40) NOT NULL DEFAULT 'NEUTRAL',
    attribution_confidence DOUBLE PRECISION NOT NULL DEFAULT 1.0,
    sequence_number INTEGER NOT NULL,
    analysis_status VARCHAR(24) NOT NULL DEFAULT 'PROVISIONAL',
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (document_id, segment_id)
);
CREATE INDEX IF NOT EXISTS idx_narration_segments_doc ON narration_segments(document_id, chapter_index, sequence_number);

CREATE TABLE IF NOT EXISTS narration_voice_assignments (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    document_id UUID NOT NULL REFERENCES narration_documents(id) ON DELETE CASCADE,
    speaker_id VARCHAR(120) NOT NULL,
    display_name VARCHAR(160) NOT NULL,
    role_type VARCHAR(32) NOT NULL DEFAULT 'CHARACTER',
    gender VARCHAR(24) NOT NULL DEFAULT 'NEUTRAL',
    voice_provider VARCHAR(32) NOT NULL DEFAULT 'DEVICE',
    voice_id VARCHAR(160),
    voice_name VARCHAR(200),
    accent VARCHAR(64),
    pitch DOUBLE PRECISION NOT NULL DEFAULT 1.0,
    speed DOUBLE PRECISION NOT NULL DEFAULT 1.0,
    is_user_override BOOLEAN NOT NULL DEFAULT FALSE,
    preview_url TEXT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (document_id, speaker_id)
);

CREATE TABLE IF NOT EXISTS narration_audio_cache (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    document_id UUID NOT NULL REFERENCES narration_documents(id) ON DELETE CASCADE,
    segment_id VARCHAR(200) NOT NULL,
    voice_id VARCHAR(160) NOT NULL,
    text_sha256 VARCHAR(64) NOT NULL,
    provider VARCHAR(32) NOT NULL DEFAULT 'ELEVENLABS',
    storage_key TEXT,
    duration_ms BIGINT NOT NULL DEFAULT 0,
    word_timings_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    cost_characters INTEGER NOT NULL DEFAULT 0,
    status VARCHAR(24) NOT NULL DEFAULT 'PENDING',
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (document_id, segment_id, voice_id)
);
CREATE INDEX IF NOT EXISTS idx_narration_audio_cache_doc ON narration_audio_cache(document_id);

CREATE TABLE IF NOT EXISTS narration_preferences (
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    book_id VARCHAR(200) NOT NULL,
    file_id VARCHAR(200) NOT NULL,
    mode VARCHAR(24) NOT NULL DEFAULT 'STANDARD_TTS',
    speed DOUBLE PRECISION NOT NULL DEFAULT 1.0,
    pitch DOUBLE PRECISION NOT NULL DEFAULT 1.0,
    device_voice_name VARCHAR(200),
    device_voice_locale VARCHAR(32),
    sleep_timer_minutes INTEGER,
    skip_footnotes BOOLEAN NOT NULL DEFAULT FALSE,
    skip_headers_footers BOOLEAN NOT NULL DEFAULT TRUE,
    skip_references BOOLEAN NOT NULL DEFAULT FALSE,
    consent_ai_analysis BOOLEAN NOT NULL DEFAULT FALSE,
    synth_mode VARCHAR(32) NOT NULL DEFAULT 'LOW_COST',
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (user_id, book_id, file_id)
);

CREATE TABLE IF NOT EXISTS narration_pronunciations (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    pattern VARCHAR(200) NOT NULL,
    replacement VARCHAR(300) NOT NULL,
    match_case BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (user_id, pattern)
);

CREATE TABLE IF NOT EXISTS narration_offline_manifests (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    document_id UUID NOT NULL REFERENCES narration_documents(id) ON DELETE CASCADE,
    chapter_index INTEGER,
    status VARCHAR(24) NOT NULL DEFAULT 'PENDING',
    segments_prepared INTEGER NOT NULL DEFAULT 0,
    segments_total INTEGER NOT NULL DEFAULT 0,
    estimated_bytes BIGINT NOT NULL DEFAULT 0,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (document_id, chapter_index)
);

ALTER TABLE ai_multivoice_segments ADD COLUMN IF NOT EXISTS narration_segment_id VARCHAR(200);
ALTER TABLE ai_multivoice_segments ADD COLUMN IF NOT EXISTS delivery_style VARCHAR(40);

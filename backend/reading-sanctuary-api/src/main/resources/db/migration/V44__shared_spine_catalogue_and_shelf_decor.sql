-- V44: Opt-in community shared edition spines keyed by ISBN + cached book cover color palette + shelf item slot layout

CREATE TABLE IF NOT EXISTS shared_edition_spines (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    isbn VARCHAR(20) NOT NULL,
    title VARCHAR(500),
    author VARCHAR(255),
    contributor_id UUID REFERENCES users(id) ON DELETE SET NULL,
    image_sha256 VARCHAR(64) NOT NULL,
    image_bytes BYTEA NOT NULL,
    width INTEGER NOT NULL,
    height INTEGER NOT NULL,
    verified_count INTEGER NOT NULL DEFAULT 1,
    report_count INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (isbn, image_sha256)
);
CREATE INDEX IF NOT EXISTS idx_shared_spines_isbn ON shared_edition_spines(isbn, verified_count DESC, created_at DESC);

ALTER TABLE books
    ADD COLUMN IF NOT EXISTS spine_source VARCHAR(32) NOT NULL DEFAULT 'designed_fallback';
ALTER TABLE books
    ADD COLUMN IF NOT EXISTS cover_palette_json JSONB;

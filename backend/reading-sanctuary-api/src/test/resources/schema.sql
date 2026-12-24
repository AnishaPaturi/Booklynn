CREATE TYPE IF NOT EXISTS reading_status AS ENUM (
    'TO_READ',
    'CURRENTLY_READING',
    'COMPLETED',
    'DNF'
);

CREATE TABLE IF NOT EXISTS sync_user_cursors (
    user_id UUID PRIMARY KEY,
    current_cursor BIGINT NOT NULL DEFAULT 0
);


-- H2 fixtures for JDBC-managed widget tables (V53/V54).
-- Entity tables are created later by Hibernate, so foreign keys to users
-- are verified separately by PostgreSQL migration tests.
CREATE TABLE IF NOT EXISTS widget_access_tokens (
 id UUID PRIMARY KEY,
 user_id UUID NOT NULL,
 token_hash VARCHAR(64) NOT NULL UNIQUE,
 device_name VARCHAR(100) NOT NULL DEFAULT 'Scriptable',
 created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP,
 expires_at TIMESTAMP WITH TIME ZONE NOT NULL,
 revoked_at TIMESTAMP WITH TIME ZONE
);
CREATE INDEX IF NOT EXISTS idx_widget_access_tokens_user ON widget_access_tokens(user_id);
CREATE TABLE IF NOT EXISTS widget_reader_snapshots (
 user_id UUID PRIMARY KEY,
 title VARCHAR(300) NOT NULL,
 book_id VARCHAR(200) NOT NULL,
 file_id VARCHAR(200) NOT NULL,
 format VARCHAR(10) NOT NULL CHECK (format IN ('PDF','EPUB')),
 page_number INTEGER NOT NULL CHECK (page_number >= 1),
 total_pages INTEGER,
 excerpt VARCHAR(4000) NOT NULL,
 dark_theme BOOLEAN NOT NULL DEFAULT FALSE,
 updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE TABLE IF NOT EXISTS widget_reader_preferences (
 user_id UUID PRIMARY KEY,
 enabled BOOLEAN NOT NULL DEFAULT FALSE
);

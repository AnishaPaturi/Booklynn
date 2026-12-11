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

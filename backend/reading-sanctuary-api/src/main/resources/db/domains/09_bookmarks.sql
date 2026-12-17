-- Domain 09: booklynn_bookmarks
CREATE TABLE IF NOT EXISTS bookmarks (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    book_id uuid NOT NULL,
    book_file_id uuid,
    label varchar(150),
    note text,
    location_type varchar(20) NOT NULL,
    location_value text NOT NULL,
    page_number integer,
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    chapter_title varchar(300),
    chapter_index integer,
    reading_cycle_id uuid,
    reading_session_id uuid,
    client_id uuid
);

CREATE TABLE IF NOT EXISTS audiobook_bookmarks (
    id uuid PRIMARY KEY,
    audiobook_id uuid NOT NULL,
    user_id uuid NOT NULL,
    track_id uuid,
    track_index integer NOT NULL DEFAULT 0,
    position_ms bigint NOT NULL DEFAULT 0,
    title varchar(250) NOT NULL,
    note text,
    category varchar(30) NOT NULL DEFAULT 'note',
    is_favorite boolean DEFAULT false,
    created_at timestamptz DEFAULT CURRENT_TIMESTAMP
);

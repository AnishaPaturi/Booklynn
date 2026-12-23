CREATE TABLE widget_reader_snapshots (
    user_id UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    title VARCHAR(300) NOT NULL,
    book_id VARCHAR(200) NOT NULL,
    file_id VARCHAR(200) NOT NULL,
    format VARCHAR(10) NOT NULL CHECK (format IN ('PDF', 'EPUB')),
    page_number INTEGER NOT NULL CHECK (page_number >= 1),
    total_pages INTEGER,
    excerpt VARCHAR(4000) NOT NULL,
    dark_theme BOOLEAN NOT NULL DEFAULT FALSE,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE widget_reader_preferences (
    user_id UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    enabled BOOLEAN NOT NULL DEFAULT FALSE
);
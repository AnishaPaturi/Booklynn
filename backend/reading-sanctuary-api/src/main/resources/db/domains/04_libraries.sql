-- Domain 04: booklynn_libraries
CREATE TABLE IF NOT EXISTS collections (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL,
    parent_id uuid,
    name varchar(100) NOT NULL,
    description text,
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS collection_books (
    collection_id uuid NOT NULL REFERENCES collections(id) ON DELETE CASCADE,
    book_id uuid NOT NULL,
    added_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (collection_id, book_id)
);

CREATE TABLE IF NOT EXISTS library_copy (
    book_id uuid PRIMARY KEY,
    revision bigint NOT NULL DEFAULT 1,
    favorite boolean NOT NULL DEFAULT false,
    details jsonb NOT NULL DEFAULT '{}'::jsonb,
    half_stars smallint CHECK (half_stars BETWEEN 0 AND 10)
);

CREATE TABLE IF NOT EXISTS library_operation (
    user_id uuid NOT NULL,
    operation_id uuid NOT NULL,
    book_id uuid NOT NULL,
    recorded_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (user_id, operation_id)
);

CREATE TABLE IF NOT EXISTS library_layout (
    user_id uuid PRIMARY KEY,
    widget_x smallint NOT NULL CHECK (widget_x BETWEEN 0 AND 100),
    widget_y smallint NOT NULL CHECK (widget_y BETWEEN 0 AND 100),
    view_mode varchar(12) NOT NULL
);

CREATE TABLE IF NOT EXISTS library_reading_cycle (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    book_id uuid NOT NULL,
    started_at date,
    completed_at date,
    stopped_at timestamptz,
    previous_status varchar(32) NOT NULL,
    page_number integer NOT NULL,
    total_pages integer,
    details jsonb NOT NULL,
    stars numeric(2,1),
    review text,
    reason varchar(100),
    archived_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS ix_library_cycle_book ON library_reading_cycle(book_id, archived_at DESC);

CREATE TABLE IF NOT EXISTS folder_watch_configs (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL,
    folder_uri text NOT NULL,
    display_name varchar(255) NOT NULL,
    platform varchar(32) NOT NULL,
    include_hidden boolean NOT NULL DEFAULT false,
    auto_scan boolean NOT NULL DEFAULT false,
    last_scanned_at timestamptz,
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (user_id, folder_uri)
);

CREATE TABLE IF NOT EXISTS scan_jobs (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL,
    folder_id uuid REFERENCES folder_watch_configs(id) ON DELETE SET NULL,
    status varchar(32) NOT NULL DEFAULT 'PENDING',
    total_files integer NOT NULL DEFAULT 0,
    processed_files integer NOT NULL DEFAULT 0,
    imported_count integer NOT NULL DEFAULT 0,
    duplicate_count integer NOT NULL DEFAULT 0,
    unsupported_count integer NOT NULL DEFAULT 0,
    failed_count integer NOT NULL DEFAULT 0,
    results_json jsonb NOT NULL DEFAULT '{}'::jsonb,
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP
);

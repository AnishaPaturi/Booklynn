-- Domain 02: booklynn_catalogue
DO $$ BEGIN
    CREATE TYPE reading_status AS ENUM ('TO_READ', 'CURRENTLY_READING', 'COMPLETED', 'DNF', 'DELETED');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

CREATE TABLE IF NOT EXISTS books (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    created_by uuid NOT NULL,
    title varchar(500) NOT NULL,
    description text,
    language varchar(50),
    publisher varchar(255),
    publication_date date,
    isbn varchar(20),
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    cover_storage_key varchar(500),
    cover_file_name varchar(255),
    cover_content_type varchar(100),
    cover_updated_at timestamptz,
    reading_status reading_status NOT NULL DEFAULT 'TO_READ'::reading_status,
    current_page integer NOT NULL DEFAULT 0,
    total_pages integer,
    reading_progress_percentage double precision,
    started_at date,
    completed_at date,
    last_read_at timestamptz,
    dnf_at timestamptz,
    dnf_reason varchar(100),
    dnf_notes text,
    previous_reading_status varchar(40),
    deleted_at timestamptz,
    rating double precision,
    rating_out_of_100 integer,
    spice_rating integer,
    mood varchar(100),
    recommendation varchar(50),
    purchase_price numeric(12,2),
    currency varchar(10) DEFAULT 'INR',
    acquisition_method varchar(50),
    purchase_date date,
    tropes text,
    series varchar(255),
    audio_duration_seconds bigint,
    historical_import_key text,
    original_cover_reference_url text,
    is_favorite boolean,
    catalogue_edition_id varchar(80)
);
CREATE INDEX IF NOT EXISTS idx_books_user ON books(created_by);

CREATE TABLE IF NOT EXISTS authors (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    name varchar(255) NOT NULL,
    biography text,
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS book_authors (
    book_id uuid NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    author_id uuid NOT NULL REFERENCES authors(id) ON DELETE CASCADE,
    PRIMARY KEY (book_id, author_id)
);

CREATE TABLE IF NOT EXISTS genres (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    name varchar(100) NOT NULL UNIQUE,
    description text,
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS book_genres (
    book_id uuid NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    genre_id uuid NOT NULL REFERENCES genres(id) ON DELETE CASCADE,
    PRIMARY KEY (book_id, genre_id)
);

CREATE TABLE IF NOT EXISTS hidden_edition (
    user_id uuid NOT NULL,
    edition varchar(100) NOT NULL,
    PRIMARY KEY (user_id, edition)
);

CREATE TABLE IF NOT EXISTS book_series_metadata (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    series_name varchar(255) NOT NULL,
    normalized_name varchar(255) NOT NULL,
    primary_author varchar(255),
    description text,
    total_planned_books integer,
    status varchar(32) NOT NULL DEFAULT 'ONGOING',
    source_provider varchar(64),
    verified boolean NOT NULL DEFAULT false,
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (normalized_name, primary_author)
);

CREATE TABLE IF NOT EXISTS book_series_entries (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    series_id uuid NOT NULL REFERENCES book_series_metadata(id) ON DELETE CASCADE,
    book_id uuid,
    external_key varchar(160),
    title varchar(500) NOT NULL,
    author varchar(255),
    isbn varchar(32),
    entry_type varchar(32) NOT NULL DEFAULT 'MAIN',
    series_position numeric(6,2),
    publication_order integer,
    recommended_order integer,
    chronological_order integer,
    publication_date date,
    cover_url text,
    is_upcoming boolean NOT NULL DEFAULT false,
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (series_id, title, entry_type)
);

CREATE TABLE IF NOT EXISTS followed_series_authors (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL,
    follow_type varchar(20) NOT NULL CHECK (follow_type IN ('SERIES', 'AUTHOR')),
    target_key varchar(255) NOT NULL,
    display_name varchar(255) NOT NULL,
    notify_releases boolean NOT NULL DEFAULT true,
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (user_id, follow_type, target_key)
);

-- Domain 10: booklynn_annotations
CREATE TABLE IF NOT EXISTS annotations (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL,
    book_id uuid NOT NULL,
    book_file_id uuid,
    type varchar(20) NOT NULL,
    selected_text text,
    note_text text,
    color varchar(30),
    page_number integer,
    location_data jsonb NOT NULL DEFAULT '{}'::jsonb,
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    chapter_title varchar(300),
    chapter_index integer,
    tags_json text NOT NULL DEFAULT '[]',
    reading_cycle_id uuid,
    client_id uuid
);

CREATE TABLE IF NOT EXISTS book_highlights (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    book_id uuid NOT NULL,
    book_file_id uuid,
    selected_text text NOT NULL,
    location_type varchar(20) NOT NULL,
    start_location text NOT NULL,
    end_location text NOT NULL,
    page_number integer,
    color varchar(20) NOT NULL DEFAULT 'YELLOW',
    annotation_note text,
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    chapter_title varchar(300),
    chapter_index integer,
    custom_label varchar(120),
    is_favorite_quote boolean NOT NULL DEFAULT false,
    reading_cycle_id uuid,
    client_id uuid
);

CREATE TABLE IF NOT EXISTS book_notes (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    book_id uuid NOT NULL,
    title varchar(200) NOT NULL,
    content text NOT NULL,
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    note_category varchar(50) NOT NULL DEFAULT 'REFLECTION',
    chapter_title varchar(300),
    chapter_index integer,
    tags_json text NOT NULL DEFAULT '[]',
    is_ai_generated boolean NOT NULL DEFAULT false,
    reading_cycle_id uuid,
    client_id uuid
);

CREATE TABLE IF NOT EXISTS book_reviews (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    book_id uuid NOT NULL,
    rating integer,
    review text,
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    spice integer,
    fluff integer,
    tear integer,
    humor integer,
    read_again boolean
);

CREATE TABLE IF NOT EXISTS illustrated_reviews (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL,
    book_id uuid NOT NULL,
    reading_cycle_id uuid,
    source_scope varchar(30) NOT NULL DEFAULT 'CURRENT_SESSION',
    title_heading varchar(160) NOT NULL DEFAULT 'BOOK REVIEW',
    rating_stars numeric(3,1),
    recommendation_verdict varchar(120),
    document_json jsonb NOT NULL,
    design_json jsonb NOT NULL,
    source_entry_ids jsonb NOT NULL DEFAULT '[]'::jsonb,
    ai_provenance jsonb NOT NULL DEFAULT '{}'::jsonb,
    generation_status varchar(32) NOT NULL DEFAULT 'MANUAL_DRAFT',
    privacy_settings jsonb NOT NULL DEFAULT '{}'::jsonb,
    version integer NOT NULL DEFAULT 1,
    is_deleted boolean NOT NULL DEFAULT false,
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS illustrated_review_versions (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    review_id uuid NOT NULL REFERENCES illustrated_reviews(id) ON DELETE CASCADE,
    version integer NOT NULL,
    document_json jsonb NOT NULL,
    design_json jsonb NOT NULL,
    change_summary varchar(300),
    edited_by varchar(32) NOT NULL DEFAULT 'USER',
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (review_id, version)
);

-- Domain 07: booklynn_reading_history
DO $$ BEGIN
    CREATE TYPE reading_status AS ENUM ('TO_READ', 'CURRENTLY_READING', 'COMPLETED', 'DNF', 'DELETED');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

CREATE TABLE IF NOT EXISTS book_reading_history (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    book_id uuid NOT NULL,
    previous_status varchar(30),
    new_status varchar(30) NOT NULL,
    current_page integer NOT NULL DEFAULT 0,
    changed_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS reading_sessions_detail (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL,
    book_id uuid NOT NULL,
    book_file_id uuid,
    reading_cycle_id uuid,
    reading_format varchar(30) NOT NULL,
    started_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    ended_at timestamptz,
    last_active_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    active_seconds integer NOT NULL DEFAULT 0,
    paused_seconds integer NOT NULL DEFAULT 0,
    pause_periods_json jsonb NOT NULL DEFAULT '[]'::jsonb,
    start_location text,
    end_location text,
    start_chapter varchar(300),
    end_chapter varchar(300),
    start_progress numeric(6,3) NOT NULL DEFAULT 0,
    end_progress numeric(6,3) NOT NULL DEFAULT 0,
    pages_read integer NOT NULL DEFAULT 0,
    chapters_completed integer NOT NULL DEFAULT 0,
    device_info varchar(200),
    session_status varchar(20) NOT NULL DEFAULT 'ACTIVE',
    is_manual boolean NOT NULL DEFAULT false,
    note text,
    client_id uuid,
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS historical_reading_events (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL,
    book_id uuid NOT NULL,
    source_dataset_key text NOT NULL,
    source_workbook_sha256 char(64) NOT NULL,
    source_sheet text NOT NULL,
    source_row integer NOT NULL,
    source_title text NOT NULL,
    source_author text,
    source_cover_url text,
    completed_year smallint NOT NULL,
    completed_month smallint NOT NULL,
    occurrence_number integer NOT NULL,
    reading_status reading_status NOT NULL DEFAULT 'COMPLETED'::reading_status,
    imported_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP
);

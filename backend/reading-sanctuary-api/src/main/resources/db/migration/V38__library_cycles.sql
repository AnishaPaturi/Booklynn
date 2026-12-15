ALTER TABLE library_copy ADD COLUMN half_stars smallint CHECK (half_stars BETWEEN 0 AND 10);

-- A new pass through the same edition must not replace the previous one.
CREATE TABLE library_reading_cycle (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    book_id uuid NOT NULL REFERENCES books(id) ON DELETE CASCADE,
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
CREATE INDEX ix_library_cycle_book ON library_reading_cycle(book_id,archived_at DESC);

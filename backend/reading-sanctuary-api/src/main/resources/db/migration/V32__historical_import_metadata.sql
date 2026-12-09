ALTER TABLE books
    ADD COLUMN IF NOT EXISTS historical_import_key VARCHAR(64);

ALTER TABLE books
    ADD COLUMN IF NOT EXISTS original_cover_reference_url TEXT;

CREATE UNIQUE INDEX IF NOT EXISTS uq_books_historical_import_key
    ON books(created_by, historical_import_key)
    WHERE historical_import_key IS NOT NULL;

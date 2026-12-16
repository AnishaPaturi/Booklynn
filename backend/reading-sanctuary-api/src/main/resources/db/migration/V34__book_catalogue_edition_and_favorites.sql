-- NULL retains the legacy favorites rule for books with no explicit choice.
ALTER TABLE books ADD COLUMN is_favorite BOOLEAN;
ALTER TABLE books ADD COLUMN catalogue_edition_id VARCHAR(80);

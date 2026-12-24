ALTER TABLE canonical_reading_positions
    ADD COLUMN chapter_fraction NUMERIC,
    ADD CONSTRAINT canonical_chapter_fraction_range
        CHECK (chapter_fraction >= 0 AND chapter_fraction < 1);

-- EPUB/audio progress is independent from printed PDF page counts.
-- Existing page-based rows are preserved; NULL uses their original ratio.
ALTER TABLE books ADD COLUMN IF NOT EXISTS reading_progress_percentage DOUBLE PRECISION;

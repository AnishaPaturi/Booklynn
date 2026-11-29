ALTER TABLE tts_playback_positions
    ADD COLUMN pdf_page_number INTEGER,
    ADD COLUMN pdf_chunk_index INTEGER,
    ADD COLUMN pdf_character_offset INTEGER,
    ADD COLUMN pdf_progress_percentage NUMERIC(5, 2),
    ADD COLUMN pdf_updated_at TIMESTAMP WITH TIME ZONE;

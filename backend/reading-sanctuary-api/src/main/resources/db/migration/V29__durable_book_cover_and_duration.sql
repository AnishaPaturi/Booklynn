CREATE TABLE book_cover_assets (
    storage_key varchar(100) PRIMARY KEY,
    content bytea NOT NULL
);
ALTER TABLE books ADD COLUMN audio_duration_seconds bigint;
UPDATE books SET audio_duration_seconds = durations.seconds
FROM (SELECT book_id, MAX(duration_seconds) AS seconds FROM book_files GROUP BY book_id) durations
WHERE books.id = durations.book_id AND durations.seconds IS NOT NULL;

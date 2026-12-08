CREATE TABLE book_binary_objects (
    storage_key text PRIMARY KEY,
    content_length bigint NOT NULL CHECK (content_length >= 0),
    created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE book_binary_chunks (
    storage_key text NOT NULL REFERENCES book_binary_objects(storage_key) ON DELETE CASCADE ON UPDATE CASCADE,
    chunk_index integer NOT NULL CHECK (chunk_index >= 0),
    content bytea NOT NULL,
    PRIMARY KEY (storage_key, chunk_index)
);

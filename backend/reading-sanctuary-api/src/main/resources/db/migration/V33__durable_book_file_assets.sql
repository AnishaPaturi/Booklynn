CREATE TABLE book_file_assets (
    storage_key varchar(1000) PRIMARY KEY,
    byte_size bigint NOT NULL
);

CREATE TABLE book_file_chunks (
    storage_key varchar(1000) NOT NULL REFERENCES book_file_assets(storage_key) ON DELETE CASCADE,
    chunk_index integer NOT NULL,
    content bytea NOT NULL,
    PRIMARY KEY (storage_key, chunk_index)
);

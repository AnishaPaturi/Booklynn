-- Domain 11: booklynn_document_metadata
CREATE TABLE IF NOT EXISTS book_files (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    book_id uuid NOT NULL,
    file_name varchar(500) NOT NULL,
    file_format varchar(10) NOT NULL,
    storage_key varchar(1000) NOT NULL,
    file_size_bytes bigint NOT NULL,
    checksum varchar(128),
    uploaded_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    storage_provider varchar(20) NOT NULL DEFAULT 'LOCAL',
    storage_status varchar(30) NOT NULL DEFAULT 'LOCAL',
    cloud_verified_at timestamptz,
    duration_seconds bigint,
    user_id uuid
);

CREATE TABLE IF NOT EXISTS book_file_assets (
    storage_key varchar(1000) PRIMARY KEY,
    byte_size bigint NOT NULL
);

CREATE TABLE IF NOT EXISTS book_file_chunks (
    storage_key varchar(1000) NOT NULL,
    chunk_index integer NOT NULL,
    content bytea NOT NULL,
    PRIMARY KEY (storage_key, chunk_index)
);

CREATE TABLE IF NOT EXISTS pending_book_uploads (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL,
    file_name varchar(500) NOT NULL,
    file_format varchar(10) NOT NULL,
    storage_key varchar(1000) NOT NULL,
    file_size_bytes bigint NOT NULL,
    checksum varchar(128),
    title varchar(500),
    author varchar(255),
    genre varchar(100),
    description text,
    isbn varchar(50),
    pages integer,
    duration_seconds integer,
    language varchar(50),
    cover_base64 text,
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    expires_at timestamptz NOT NULL,
    series varchar(255)
);

CREATE TABLE IF NOT EXISTS account_storage_cleanup (
    id bigserial PRIMARY KEY,
    is_cover boolean NOT NULL,
    storage_key varchar(500) NOT NULL,
    next_attempt_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS upload_chunk_sessions (
    upload_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL,
    book_id uuid,
    file_name varchar(500) NOT NULL,
    file_format varchar(16) NOT NULL,
    total_size_bytes bigint NOT NULL,
    chunk_size_bytes integer NOT NULL,
    total_chunks integer NOT NULL,
    received_chunks integer NOT NULL DEFAULT 0,
    sha256_checksum varchar(128),
    temp_dir varchar(600),
    storage_key varchar(600),
    status varchar(32) NOT NULL DEFAULT 'ACTIVE',
    error_message text,
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    expires_at timestamptz NOT NULL DEFAULT (CURRENT_TIMESTAMP + INTERVAL '7 days')
);

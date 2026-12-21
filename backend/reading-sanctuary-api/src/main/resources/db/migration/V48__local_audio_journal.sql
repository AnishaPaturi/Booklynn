CREATE TABLE local_audio_journal (
    user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    book_id uuid NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    entry_id uuid NOT NULL,
    kind varchar(8) NOT NULL CHECK (kind IN ('bookmark','session')),
    changed_at timestamptz NOT NULL,
    deleted boolean NOT NULL,
    track_sha256 varchar(64),
    position_ms bigint CHECK (position_ms >= 0),
    title varchar(256),
    note varchar(4096),
    category varchar(32),
    favorite boolean NOT NULL,
    created_at timestamptz NOT NULL,
    ended_at timestamptz,
    listened_ms bigint CHECK (listened_ms >= 0),
    PRIMARY KEY (user_id,book_id,entry_id),
    FOREIGN KEY (user_id,track_sha256) REFERENCES local_file_fingerprints(user_id,sha256) ON DELETE CASCADE
);

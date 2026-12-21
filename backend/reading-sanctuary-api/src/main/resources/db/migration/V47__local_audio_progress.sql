CREATE TABLE local_audio_progress (
    user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    book_id uuid NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    track_sha256 varchar(64) NOT NULL CHECK (track_sha256 ~ '^[a-f0-9]{64}$'),
    position_ms bigint NOT NULL CHECK (position_ms >= 0),
    playback_speed double precision NOT NULL CHECK (playback_speed BETWEEN 0.25 AND 4),
    completed boolean NOT NULL DEFAULT false,
    listened_at timestamptz NOT NULL,
    PRIMARY KEY (user_id, book_id),
    FOREIGN KEY (user_id, track_sha256) REFERENCES local_file_fingerprints(user_id, sha256) ON DELETE CASCADE
);

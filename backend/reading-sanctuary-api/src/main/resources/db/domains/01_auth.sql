-- Domain 01: booklynn_auth
CREATE TABLE IF NOT EXISTS users (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    email varchar(255) NOT NULL UNIQUE,
    password_hash varchar(255),
    is_active boolean NOT NULL DEFAULT true,
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    display_name varchar(100),
    profile_picture_url varchar(2048),
    google_sub varchar(255),
    gender varchar(20),
    recovery_code_hash varchar(64),
    username varchar(32),
    bio text,
    avatar_id varchar(64),
    avatar_frame varchar(64),
    timezone varchar(64) DEFAULT 'UTC'
);

CREATE TABLE IF NOT EXISTS reader_setup (
    user_id uuid PRIMARY KEY,
    revision bigint NOT NULL DEFAULT 0,
    step integer NOT NULL DEFAULT 1 CHECK (step BETWEEN 1 AND 24),
    complete boolean NOT NULL DEFAULT false,
    answers jsonb NOT NULL DEFAULT '{}'::jsonb,
    username varchar(24) UNIQUE,
    updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS user_devices (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL,
    fcm_token varchar(512) NOT NULL,
    platform varchar(32) NOT NULL,
    device_name varchar(150),
    device_fingerprint varchar(150),
    is_active boolean NOT NULL DEFAULT true,
    last_seen_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_user_devices_user ON user_devices(user_id);

CREATE TABLE IF NOT EXISTS sync_devices (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL,
    device_name varchar(150) NOT NULL,
    platform varchar(30) NOT NULL,
    last_sync_cursor bigint NOT NULL DEFAULT 0,
    last_seen_at timestamptz,
    is_active boolean NOT NULL DEFAULT true,
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS sync_user_cursors (
    user_id uuid PRIMARY KEY,
    current_cursor bigint NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS sync_processed_changes (
    client_change_id varchar(100) PRIMARY KEY,
    user_id uuid NOT NULL,
    device_id uuid NOT NULL,
    processed_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS sync_change_log (
    id bigserial PRIMARY KEY,
    user_id uuid NOT NULL,
    cursor bigint NOT NULL,
    entity_type varchar(50) NOT NULL,
    entity_id varchar(100) NOT NULL,
    operation varchar(20) NOT NULL,
    entity_version bigint NOT NULL DEFAULT 1,
    payload text,
    changed_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_sync_change_log_user ON sync_change_log(user_id, cursor);

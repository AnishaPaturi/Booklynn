-- Domain 15: booklynn_preferences
CREATE TABLE IF NOT EXISTS reader_preferences (
    user_id uuid NOT NULL,
    scope_key varchar(64) NOT NULL,
    preferences_json jsonb NOT NULL,
    revision bigint NOT NULL DEFAULT 1,
    updated_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (user_id, scope_key)
);

CREATE TABLE IF NOT EXISTS user_settings_profiles (
    user_id uuid NOT NULL,
    category varchar(64) NOT NULL,
    settings_json jsonb NOT NULL DEFAULT '{}'::jsonb,
    revision bigint NOT NULL DEFAULT 1,
    updated_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (user_id, category)
);

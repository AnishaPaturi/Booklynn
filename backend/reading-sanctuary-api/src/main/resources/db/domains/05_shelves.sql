-- Domain 05: booklynn_shelves
CREATE TABLE IF NOT EXISTS bookshelves (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL,
    name varchar(100) NOT NULL,
    description text,
    color varchar(20),
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    theme_color varchar(30),
    accent_color varchar(30),
    icon varchar(100),
    background_style varchar(50) DEFAULT 'solid',
    layout_style varchar(50) DEFAULT 'shelf',
    is_favorite boolean DEFAULT false,
    sort_order integer DEFAULT 0,
    arrangement_config text
);

CREATE TABLE IF NOT EXISTS bookshelf_books (
    bookshelf_id uuid NOT NULL REFERENCES bookshelves(id) ON DELETE CASCADE,
    book_id uuid NOT NULL,
    added_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (bookshelf_id, book_id)
);

CREATE TABLE IF NOT EXISTS book_size_customizations (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL,
    book_id uuid NOT NULL,
    height_factor double precision NOT NULL DEFAULT 1.0,
    preset_size varchar(10) NOT NULL DEFAULT 'M',
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS shelf_scene (
    user_id uuid NOT NULL,
    shelf varchar(36) NOT NULL,
    revision bigint NOT NULL CHECK (revision > 0),
    scene jsonb NOT NULL,
    PRIMARY KEY (user_id, shelf, revision)
);

CREATE TABLE IF NOT EXISTS shelf_decorations (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL,
    shelf_id uuid REFERENCES bookshelves(id) ON DELETE CASCADE,
    tier_index integer NOT NULL DEFAULT 0,
    decoration_key varchar(80) NOT NULL,
    display_name varchar(120) NOT NULL,
    is_3d boolean NOT NULL DEFAULT false,
    position_x double precision NOT NULL DEFAULT 0,
    position_y double precision NOT NULL DEFAULT 0,
    scale double precision NOT NULL DEFAULT 1.0,
    rotation_deg double precision NOT NULL DEFAULT 0,
    appearance_json jsonb NOT NULL DEFAULT '{}'::jsonb,
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS figurine_profiles (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL,
    shelf_id uuid REFERENCES bookshelves(id) ON DELETE SET NULL,
    character_name varchar(160) NOT NULL,
    book_title varchar(300),
    author_name varchar(255),
    series_name varchar(255),
    appearance_description text,
    tier_index integer NOT NULL DEFAULT 0,
    position_x double precision NOT NULL DEFAULT 0,
    pose varchar(64) NOT NULL DEFAULT 'STANDING',
    scale double precision NOT NULL DEFAULT 1.0,
    rotation_deg double precision NOT NULL DEFAULT 0,
    rig_config_json jsonb NOT NULL DEFAULT '{}'::jsonb,
    current_version integer NOT NULL DEFAULT 1,
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS figurine_versions (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    figurine_id uuid NOT NULL REFERENCES figurine_profiles(id) ON DELETE CASCADE,
    version integer NOT NULL,
    instruction_text text,
    rig_config_json jsonb NOT NULL,
    pose varchar(64) NOT NULL,
    tier_index integer NOT NULL DEFAULT 0,
    position_x double precision NOT NULL DEFAULT 0,
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (figurine_id, version)
);

ALTER TABLE figurine_profiles
    ADD COLUMN IF NOT EXISTS system_shelf_id VARCHAR(64);

ALTER TABLE figurine_profiles
    DROP CONSTRAINT IF EXISTS chk_figurine_system_shelf;

ALTER TABLE figurine_profiles
    ADD CONSTRAINT chk_figurine_system_shelf
    CHECK (
        system_shelf_id IS NULL OR (
            shelf_id IS NULL AND system_shelf_id IN (
                'system:all',
                'system:currently_reading',
                'system:want_to_read',
                'system:completed',
                'system:dnf'
            )
        )
    );

CREATE INDEX IF NOT EXISTS idx_figurine_system_shelf
    ON figurine_profiles(user_id, system_shelf_id);

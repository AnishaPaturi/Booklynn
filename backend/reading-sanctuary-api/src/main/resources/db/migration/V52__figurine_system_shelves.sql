ALTER TABLE figurine_profiles
    ADD COLUMN IF NOT EXISTS system_shelf_id VARCHAR(64);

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
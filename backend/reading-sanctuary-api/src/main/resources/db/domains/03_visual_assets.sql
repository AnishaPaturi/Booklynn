-- Domain 03: booklynn_visual_assets
CREATE TABLE IF NOT EXISTS book_cover_assets (
    storage_key varchar(100) PRIMARY KEY,
    content bytea NOT NULL
);

CREATE TABLE IF NOT EXISTS jacket_image (
    owner_id uuid NOT NULL,
    digest varchar(64) NOT NULL,
    jpeg bytea NOT NULL CHECK (octet_length(jpeg) <= 1048576),
    PRIMARY KEY (owner_id, digest)
);

CREATE TABLE IF NOT EXISTS jacket_side (
    book_id uuid NOT NULL,
    side varchar(5) NOT NULL CHECK (side IN ('back', 'spine')),
    owner_id uuid NOT NULL,
    digest varchar(64) NOT NULL,
    PRIMARY KEY (book_id, side),
    FOREIGN KEY (owner_id, digest) REFERENCES jacket_image(owner_id, digest) ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS jacket_refs ON jacket_side(owner_id, digest);

CREATE OR REPLACE FUNCTION release_unused_jacket() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    DELETE FROM jacket_image i WHERE i.owner_id=OLD.owner_id AND i.digest=OLD.digest
        AND NOT EXISTS (SELECT 1 FROM jacket_side s WHERE s.owner_id=i.owner_id AND s.digest=i.digest);
    RETURN OLD;
END;
$$;
DROP TRIGGER IF EXISTS release_side ON jacket_side;
CREATE TRIGGER release_side AFTER UPDATE OR DELETE ON jacket_side
FOR EACH ROW EXECUTE FUNCTION release_unused_jacket();

CREATE TABLE IF NOT EXISTS spine_acquisition_jobs (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL,
    book_id uuid NOT NULL,
    stage varchar(20) NOT NULL CHECK (stage IN ('STAGE_A_AUTO', 'STAGE_B_PHOTO', 'STAGE_C_IMAGE', 'STAGE_D_DESIGNED')),
    status varchar(32) NOT NULL DEFAULT 'PENDING',
    edition_verified boolean NOT NULL DEFAULT false,
    source_label varchar(120),
    confidence numeric(4,3) DEFAULT 0,
    is_designed_fallback boolean NOT NULL DEFAULT false,
    diagnostics_json jsonb NOT NULL DEFAULT '{}'::jsonb,
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_spine_jobs_book ON spine_acquisition_jobs(book_id, updated_at DESC);

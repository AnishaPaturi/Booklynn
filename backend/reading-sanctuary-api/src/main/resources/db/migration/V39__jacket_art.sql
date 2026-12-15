-- Only normalized assets are retained. No original photos, EXIF or public URLs.
CREATE TABLE jacket_image (
    owner_id uuid REFERENCES users(id) ON DELETE CASCADE,
    digest varchar(64) NOT NULL,
    jpeg bytea NOT NULL CHECK(octet_length(jpeg) <= 1048576),
    PRIMARY KEY(owner_id,digest)
);
CREATE TABLE jacket_side (
    book_id uuid REFERENCES books(id) ON DELETE CASCADE,
    side varchar(5) NOT NULL CHECK(side IN ('back','spine')),
    owner_id uuid NOT NULL,
    digest varchar(64) NOT NULL,
    PRIMARY KEY(book_id,side),
    FOREIGN KEY(owner_id,digest) REFERENCES jacket_image(owner_id,digest) ON DELETE CASCADE
);
CREATE INDEX jacket_refs ON jacket_side(owner_id,digest);
CREATE FUNCTION release_unused_jacket() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    DELETE FROM jacket_image i WHERE i.owner_id=OLD.owner_id AND i.digest=OLD.digest
        AND NOT EXISTS (SELECT 1 FROM jacket_side s WHERE s.owner_id=i.owner_id AND s.digest=i.digest);
    RETURN OLD;
END;
$$;
CREATE TRIGGER release_side AFTER UPDATE OR DELETE ON jacket_side
FOR EACH ROW EXECUTE FUNCTION release_unused_jacket();

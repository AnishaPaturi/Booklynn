CREATE TABLE shelf_scene (
 user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
 shelf varchar(36) NOT NULL,
 revision bigint NOT NULL CHECK (revision > 0),
 scene jsonb NOT NULL,
 PRIMARY KEY (user_id,shelf,revision)
);

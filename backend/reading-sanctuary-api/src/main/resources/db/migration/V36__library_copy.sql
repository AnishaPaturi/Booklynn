-- Per-copy state stays separate from shared authors and catalogue media.
CREATE TABLE library_copy (
    book_id uuid PRIMARY KEY REFERENCES books(id) ON DELETE CASCADE,
    revision bigint NOT NULL DEFAULT 1,
    favorite boolean NOT NULL DEFAULT false,
    details jsonb NOT NULL DEFAULT '{}'
);
CREATE TABLE library_operation (
    user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    operation_id uuid NOT NULL,
    book_id uuid NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    recorded_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY(user_id,operation_id)
);
CREATE TABLE hidden_edition (
    user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    edition varchar(100) NOT NULL,
    PRIMARY KEY(user_id,edition)
);

CREATE TABLE reader_setup (
 user_id uuid PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
 revision bigint NOT NULL DEFAULT 0,
 step integer NOT NULL DEFAULT 1 CHECK(step BETWEEN 1 AND 23),
 complete boolean NOT NULL DEFAULT false,
 answers jsonb NOT NULL DEFAULT '{}',
 username varchar(24) UNIQUE,
 updated_at timestamptz NOT NULL DEFAULT now()
);

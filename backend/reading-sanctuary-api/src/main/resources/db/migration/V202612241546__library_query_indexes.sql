-- Support owner-scoped library ordering and completed-book analytics.
-- Preserve existing ownership, status, attachment and history indexes.
CREATE INDEX IF NOT EXISTS idx_books_owner_created_id
    ON books (created_by, created_at DESC, id DESC);

CREATE INDEX IF NOT EXISTS idx_books_owner_status_completed
    ON books (created_by, reading_status, completed_at);

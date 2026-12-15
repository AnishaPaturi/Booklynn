CREATE TABLE library_layout (
    user_id uuid PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    widget_x smallint NOT NULL CHECK (widget_x BETWEEN 0 AND 100),
    widget_y smallint NOT NULL CHECK (widget_y BETWEEN 0 AND 100),
    view_mode varchar(12) NOT NULL
);

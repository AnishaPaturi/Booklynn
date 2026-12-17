-- Domain 16: booklynn_notifications
CREATE TABLE IF NOT EXISTS notifications (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL,
    category varchar(32) NOT NULL,
    kind varchar(64) NOT NULL,
    dedupe_key varchar(180) NOT NULL,
    title varchar(200) NOT NULL,
    body text NOT NULL,
    action_route varchar(255),
    reference_id varchar(128),
    is_read boolean NOT NULL DEFAULT false,
    read_at timestamptz,
    pushed_at timestamptz,
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS notification_preferences (
    user_id uuid PRIMARY KEY,
    daily_reading_reminders boolean NOT NULL DEFAULT true,
    reading_milestones boolean NOT NULL DEFAULT true,
    review_reminders boolean NOT NULL DEFAULT true,
    tbr_reminders boolean NOT NULL DEFAULT false,
    monthly_reports boolean NOT NULL DEFAULT true,
    product_updates boolean NOT NULL DEFAULT false,
    reminder_hour integer NOT NULL DEFAULT 20,
    reminder_minute integer NOT NULL DEFAULT 0,
    timezone varchar(64) NOT NULL DEFAULT 'UTC',
    updated_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP
);

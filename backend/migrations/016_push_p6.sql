-- Phase 6: quiet hours + push job retry/DLQ.

ALTER TABLE privacy_settings
    ADD COLUMN IF NOT EXISTS quiet_hours_enabled BOOLEAN NOT NULL DEFAULT false,
    ADD COLUMN IF NOT EXISTS quiet_hours_start SMALLINT NOT NULL DEFAULT 1320,
    ADD COLUMN IF NOT EXISTS quiet_hours_end SMALLINT NOT NULL DEFAULT 480;

ALTER TABLE privacy_settings
    DROP CONSTRAINT IF EXISTS privacy_quiet_start_check;
ALTER TABLE privacy_settings
    ADD CONSTRAINT privacy_quiet_start_check CHECK (quiet_hours_start >= 0 AND quiet_hours_start < 1440);
ALTER TABLE privacy_settings
    DROP CONSTRAINT IF EXISTS privacy_quiet_end_check;
ALTER TABLE privacy_settings
    ADD CONSTRAINT privacy_quiet_end_check CHECK (quiet_hours_end >= 0 AND quiet_hours_end < 1440);

CREATE TABLE IF NOT EXISTS push_jobs (
    id UUID PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    device_id UUID NULL REFERENCES devices(id) ON DELETE SET NULL,
    provider TEXT NOT NULL DEFAULT '',
    payload JSONB NOT NULL,
    attempts INT NOT NULL DEFAULT 0,
    status TEXT NOT NULL DEFAULT 'pending',
    last_error TEXT NOT NULL DEFAULT '',
    available_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT push_jobs_status_check CHECK (status IN ('pending', 'sent', 'failed', 'dlq'))
);

CREATE INDEX IF NOT EXISTS push_jobs_due_idx
    ON push_jobs (available_at)
    WHERE status = 'pending';

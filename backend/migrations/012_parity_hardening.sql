-- Parity hardening: E2EE envelopes, push delivery log, abuse reports.

ALTER TABLE messages
    ADD COLUMN IF NOT EXISTS envelope BYTEA NULL;

CREATE TABLE IF NOT EXISTS push_delivery_log (
    id UUID PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    device_id UUID NULL REFERENCES devices(id) ON DELETE SET NULL,
    provider TEXT NOT NULL,
    message_id UUID NULL,
    status TEXT NOT NULL,
    detail TEXT NOT NULL DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS push_delivery_log_user_created_idx
    ON push_delivery_log (user_id, created_at DESC);

CREATE TABLE IF NOT EXISTS abuse_reports (
    id UUID PRIMARY KEY,
    reporter_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    target_user_id UUID NULL REFERENCES users(id) ON DELETE SET NULL,
    target_message_id UUID NULL,
    reason TEXT NOT NULL,
    detail TEXT NOT NULL DEFAULT '',
    status TEXT NOT NULL DEFAULT 'open',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT abuse_report_status_check CHECK (status IN ('open', 'reviewed', 'closed'))
);

CREATE INDEX IF NOT EXISTS abuse_reports_created_idx ON abuse_reports (created_at DESC);

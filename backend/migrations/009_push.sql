-- Phase 6: push tokens + mute already on members.

CREATE TABLE IF NOT EXISTS push_tokens (
    device_id UUID PRIMARY KEY REFERENCES devices(id) ON DELETE CASCADE,
    provider TEXT NOT NULL,
    token TEXT NOT NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT push_provider_check CHECK (provider IN ('fcm', 'apns', 'web'))
);

CREATE INDEX IF NOT EXISTS idx_push_tokens_token ON push_tokens (token);

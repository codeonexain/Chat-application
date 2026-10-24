-- Phase 3: encrypted backups + conversation E2EE flag.

ALTER TABLE conversations
    ADD COLUMN IF NOT EXISTS e2ee_required BOOLEAN NOT NULL DEFAULT FALSE;

CREATE TABLE IF NOT EXISTS encrypted_backups (
    id UUID PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    device_id UUID NULL REFERENCES devices(id) ON DELETE SET NULL,
    storage_key TEXT NOT NULL,
    byte_size BIGINT NOT NULL DEFAULT 0,
    content_type TEXT NOT NULL DEFAULT 'application/octet-stream',
    label TEXT NOT NULL DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS encrypted_backups_user_created_idx
    ON encrypted_backups (user_id, created_at DESC);

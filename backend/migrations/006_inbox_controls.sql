-- Phase 2C: mute / archive / pin / clear-chat (per-member).

ALTER TABLE conversation_members
    ADD COLUMN IF NOT EXISTS muted_until TIMESTAMPTZ NULL,
    ADD COLUMN IF NOT EXISTS archived_at TIMESTAMPTZ NULL,
    ADD COLUMN IF NOT EXISTS pinned_at TIMESTAMPTZ NULL,
    ADD COLUMN IF NOT EXISTS cleared_before_seq BIGINT NOT NULL DEFAULT 0;

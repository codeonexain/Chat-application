-- Phase 4 completion: per-invite approval flag + message mentions.

ALTER TABLE group_invite_links
    ADD COLUMN IF NOT EXISTS requires_approval BOOLEAN NOT NULL DEFAULT FALSE;

ALTER TABLE messages
    ADD COLUMN IF NOT EXISTS mentioned_user_ids UUID[] NOT NULL DEFAULT '{}';

CREATE INDEX IF NOT EXISTS messages_mentions_gin
    ON messages USING GIN (mentioned_user_ids);

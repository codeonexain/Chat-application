-- Phase 2B: forward, star, presence last_seen, reply quote support columns.

ALTER TABLE users
    ADD COLUMN IF NOT EXISTS last_seen_at TIMESTAMPTZ NULL;

ALTER TABLE messages
    ADD COLUMN IF NOT EXISTS forwarded_from_id UUID NULL REFERENCES messages(id);

CREATE TABLE IF NOT EXISTS message_stars (
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    message_id UUID NOT NULL REFERENCES messages(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (user_id, message_id)
);

CREATE INDEX IF NOT EXISTS idx_message_stars_user_created
    ON message_stars (user_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_messages_conversation_body_trgm
    ON messages (conversation_id);

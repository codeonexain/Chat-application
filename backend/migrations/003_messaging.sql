-- Phase 2: 1:1 conversations, ordered messages, delivery, sync cursors, contacts.

ALTER TABLE users
    ADD COLUMN IF NOT EXISTS email_hash TEXT;

UPDATE users
SET email_hash = encode(sha256(convert_to(lower(email), 'UTF8')), 'hex')
WHERE email_hash IS NULL;

CREATE UNIQUE INDEX IF NOT EXISTS idx_users_email_hash ON users (email_hash);

ALTER TABLE conversations
    ADD COLUMN IF NOT EXISTS type TEXT NOT NULL DEFAULT 'direct',
    ADD COLUMN IF NOT EXISTS next_seq BIGINT NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS created_by UUID NULL REFERENCES users(id),
    ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'conversations_type_check') THEN
        ALTER TABLE conversations
            ADD CONSTRAINT conversations_type_check CHECK (type IN ('direct', 'group'));
    END IF;
END $$;

CREATE TABLE IF NOT EXISTS direct_pairs (
    user_a UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    user_b UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    conversation_id UUID NOT NULL UNIQUE REFERENCES conversations(id) ON DELETE CASCADE,
    PRIMARY KEY (user_a, user_b),
    CONSTRAINT direct_pairs_order CHECK (user_a < user_b)
);

ALTER TABLE conversation_members
    ADD COLUMN IF NOT EXISTS role TEXT NOT NULL DEFAULT 'member',
    ADD COLUMN IF NOT EXISTS left_at TIMESTAMPTZ NULL,
    ADD COLUMN IF NOT EXISTS last_read_seq BIGINT NOT NULL DEFAULT 0;

-- Extend messages for idempotency + ordering. Keep body as plaintext until Phase 3 E2EE.
ALTER TABLE messages
    ADD COLUMN IF NOT EXISTS sender_device_id UUID NULL REFERENCES devices(id),
    ADD COLUMN IF NOT EXISTS client_message_id UUID NULL,
    ADD COLUMN IF NOT EXISTS seq BIGINT,
    ADD COLUMN IF NOT EXISTS reply_to_id UUID NULL REFERENCES messages(id),
    ADD COLUMN IF NOT EXISTS edited_at TIMESTAMPTZ NULL,
    ADD COLUMN IF NOT EXISTS deleted_for_everyone_at TIMESTAMPTZ NULL,
    ADD COLUMN IF NOT EXISTS deleted_body_placeholder TEXT NULL;

-- Backfill seq for legacy rows if any.
WITH ordered AS (
    SELECT id, conversation_id,
           ROW_NUMBER() OVER (PARTITION BY conversation_id ORDER BY created_at, id) AS rn
    FROM messages
    WHERE seq IS NULL
)
UPDATE messages m
SET seq = o.rn
FROM ordered o
WHERE m.id = o.id;

UPDATE conversations c
SET next_seq = COALESCE((SELECT MAX(seq) FROM messages m WHERE m.conversation_id = c.id), 0);

CREATE UNIQUE INDEX IF NOT EXISTS idx_messages_conversation_seq
    ON messages (conversation_id, seq);

CREATE UNIQUE INDEX IF NOT EXISTS idx_messages_client_idempotency
    ON messages (sender_device_id, client_message_id)
    WHERE sender_device_id IS NOT NULL AND client_message_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_messages_conversation_created_v2
    ON messages (conversation_id, created_at);

CREATE TABLE IF NOT EXISTS message_delivery (
    message_id UUID NOT NULL REFERENCES messages(id) ON DELETE CASCADE,
    recipient_user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    state TEXT NOT NULL DEFAULT 'sent',
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (message_id, recipient_user_id),
    CONSTRAINT delivery_state_check CHECK (state IN ('sent', 'delivered', 'read'))
);

CREATE TABLE IF NOT EXISTS message_reactions (
    message_id UUID NOT NULL REFERENCES messages(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    emoji TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (message_id, user_id, emoji)
);

CREATE TABLE IF NOT EXISTS conversation_events (
    id UUID PRIMARY KEY,
    conversation_id UUID NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
    seq BIGINT NOT NULL,
    kind TEXT NOT NULL,
    payload JSONB NOT NULL DEFAULT '{}',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (conversation_id, seq)
);

CREATE TABLE IF NOT EXISTS contacts (
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    contact_user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (user_id, contact_user_id),
    CONSTRAINT contacts_no_self CHECK (user_id <> contact_user_id)
);

CREATE TABLE IF NOT EXISTS device_sync_cursors (
    device_id UUID PRIMARY KEY REFERENCES devices(id) ON DELETE CASCADE,
    cursor JSONB NOT NULL DEFAULT '{}',
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

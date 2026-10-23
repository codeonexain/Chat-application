-- Phase 5: media objects for uploads / voice notes.

CREATE TABLE IF NOT EXISTS media_objects (
    id UUID PRIMARY KEY,
    owner_user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    storage_key TEXT NOT NULL,
    content_type TEXT NOT NULL,
    byte_size BIGINT NOT NULL DEFAULT 0,
    sha256 TEXT NULL,
    status TEXT NOT NULL DEFAULT 'pending',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT media_status_check CHECK (status IN ('pending', 'uploaded', 'attached', 'orphaned', 'deleted'))
);

ALTER TABLE messages
    ADD COLUMN IF NOT EXISTS media_id UUID NULL REFERENCES media_objects(id),
    ADD COLUMN IF NOT EXISTS message_type TEXT NOT NULL DEFAULT 'text';

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'messages_type_check') THEN
        ALTER TABLE messages
            ADD CONSTRAINT messages_type_check
            CHECK (message_type IN ('text', 'media', 'voice', 'system'));
    END IF;
END $$;

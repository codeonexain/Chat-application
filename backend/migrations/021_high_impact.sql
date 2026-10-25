-- High-impact WhatsApp parity (no phone/username identity).

-- Chat lists (filters)
CREATE TABLE IF NOT EXISTS chat_lists (
    id UUID PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS chat_lists_user_idx ON chat_lists (user_id);

CREATE TABLE IF NOT EXISTS chat_list_members (
    list_id UUID NOT NULL REFERENCES chat_lists (id) ON DELETE CASCADE,
    conversation_id UUID NOT NULL REFERENCES conversations (id) ON DELETE CASCADE,
    PRIMARY KEY (list_id, conversation_id)
);

-- Scheduled messages + calls
CREATE TABLE IF NOT EXISTS scheduled_messages (
    id UUID PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    conversation_id UUID NOT NULL REFERENCES conversations (id) ON DELETE CASCADE,
    body TEXT NOT NULL,
    message_type TEXT NOT NULL DEFAULT 'text',
    run_at TIMESTAMPTZ NOT NULL,
    status TEXT NOT NULL DEFAULT 'pending'
        CHECK (status IN ('pending', 'sent', 'cancelled', 'failed')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    sent_message_id UUID NULL
);
CREATE INDEX IF NOT EXISTS scheduled_messages_due_idx
    ON scheduled_messages (status, run_at);

CREATE TABLE IF NOT EXISTS scheduled_calls (
    id UUID PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    conversation_id UUID NOT NULL REFERENCES conversations (id) ON DELETE CASCADE,
    kind TEXT NOT NULL DEFAULT 'voice' CHECK (kind IN ('voice', 'video')),
    run_at TIMESTAMPTZ NOT NULL,
    status TEXT NOT NULL DEFAULT 'pending'
        CHECK (status IN ('pending', 'notified', 'cancelled')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Community events
CREATE TABLE IF NOT EXISTS community_events (
    id UUID PRIMARY KEY,
    community_id UUID NOT NULL REFERENCES communities (id) ON DELETE CASCADE,
    creator_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    title TEXT NOT NULL,
    description TEXT NOT NULL DEFAULT '',
    starts_at TIMESTAMPTZ NOT NULL,
    ends_at TIMESTAMPTZ NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS community_event_rsvps (
    event_id UUID NOT NULL REFERENCES community_events (id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    response TEXT NOT NULL CHECK (response IN ('going', 'maybe', 'cant')),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (event_id, user_id)
);

CREATE TABLE IF NOT EXISTS community_announcements (
    id UUID PRIMARY KEY,
    community_id UUID NOT NULL REFERENCES communities (id) ON DELETE CASCADE,
    author_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    body TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Voice rooms
CREATE TABLE IF NOT EXISTS voice_rooms (
    id UUID PRIMARY KEY,
    conversation_id UUID NOT NULL REFERENCES conversations (id) ON DELETE CASCADE,
    created_by UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    title TEXT NOT NULL DEFAULT 'Voice chat',
    status TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'closed')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    closed_at TIMESTAMPTZ NULL
);

CREATE TABLE IF NOT EXISTS voice_room_participants (
    room_id UUID NOT NULL REFERENCES voice_rooms (id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    joined_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    left_at TIMESTAMPTZ NULL,
    PRIMARY KEY (room_id, user_id)
);

-- Group / link calls
ALTER TABLE call_sessions
    ADD COLUMN IF NOT EXISTS is_group BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS link_token TEXT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS call_sessions_link_token_uidx
    ON call_sessions (link_token) WHERE link_token IS NOT NULL;

CREATE TABLE IF NOT EXISTS call_participants (
    call_id UUID NOT NULL REFERENCES call_sessions (id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    role TEXT NOT NULL DEFAULT 'callee' CHECK (role IN ('caller', 'callee', 'joined')),
    status TEXT NOT NULL DEFAULT 'ringing'
        CHECK (status IN ('ringing', 'accepted', 'rejected', 'left', 'missed')),
    joined_at TIMESTAMPTZ NULL,
    PRIMARY KEY (call_id, user_id)
);

-- Channel reactions + media on posts
ALTER TABLE channel_posts
    ADD COLUMN IF NOT EXISTS media_id UUID NULL REFERENCES media_objects (id);

CREATE TABLE IF NOT EXISTS channel_post_reactions (
    post_id UUID NOT NULL REFERENCES channel_posts (id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    emoji TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (post_id, user_id)
);

-- Status music / mention fields (product lite)
ALTER TABLE status_posts
    ADD COLUMN IF NOT EXISTS music_title TEXT NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS mentioned_conversation_id UUID NULL REFERENCES conversations (id);

-- Companion device sync cursors
CREATE TABLE IF NOT EXISTS device_sync_cursors (
    device_id UUID NOT NULL REFERENCES devices (id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    last_seq BIGINT NOT NULL DEFAULT 0,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (device_id)
);

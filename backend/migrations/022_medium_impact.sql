-- Medium-impact WhatsApp parity (no phone/username identity, no Meta AI/Business).

-- Expand message types for rich payloads (body may hold JSON for location/contact/album).
ALTER TABLE messages DROP CONSTRAINT IF EXISTS messages_message_type_check;
ALTER TABLE messages
    ADD CONSTRAINT messages_message_type_check
    CHECK (message_type IN (
        'text', 'media', 'voice', 'system', 'sticker', 'gif', 'poll',
        'location', 'live_location', 'contact', 'album', 'document'
    ));

-- Edit history (keep last revisions)
CREATE TABLE IF NOT EXISTS message_edit_history (
    id UUID PRIMARY KEY,
    message_id UUID NOT NULL REFERENCES messages (id) ON DELETE CASCADE,
    editor_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    previous_body TEXT NOT NULL,
    edited_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS message_edit_history_msg_idx
    ON message_edit_history (message_id, edited_at DESC);

-- Per-chat theme / wallpaper (per user)
CREATE TABLE IF NOT EXISTS conversation_themes (
    user_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    conversation_id UUID NOT NULL REFERENCES conversations (id) ON DELETE CASCADE,
    wallpaper_key TEXT NOT NULL DEFAULT 'default',
    wallpaper_url TEXT NOT NULL DEFAULT '',
    bubble_tint TEXT NOT NULL DEFAULT '',
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (user_id, conversation_id)
);

-- Broadcast lists (distinct from channels)
CREATE TABLE IF NOT EXISTS broadcast_lists (
    id UUID PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS broadcast_lists_user_idx ON broadcast_lists (user_id);

CREATE TABLE IF NOT EXISTS broadcast_list_members (
    list_id UUID NOT NULL REFERENCES broadcast_lists (id) ON DELETE CASCADE,
    peer_user_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    PRIMARY KEY (list_id, peer_user_id)
);

-- Chat calendar / meetup events with RSVP.
-- Named separately: conversation_events (003) is the seq/kind/payload sync log.
CREATE TABLE IF NOT EXISTS conversation_calendar_events (
    id UUID PRIMARY KEY,
    conversation_id UUID NOT NULL REFERENCES conversations (id) ON DELETE CASCADE,
    creator_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    title TEXT NOT NULL,
    description TEXT NOT NULL DEFAULT '',
    starts_at TIMESTAMPTZ NOT NULL,
    ends_at TIMESTAMPTZ NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS conversation_calendar_events_conv_idx
    ON conversation_calendar_events (conversation_id, starts_at);

CREATE TABLE IF NOT EXISTS conversation_calendar_event_rsvps (
    event_id UUID NOT NULL REFERENCES conversation_calendar_events (id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    response TEXT NOT NULL CHECK (response IN ('going', 'maybe', 'cant')),
    plus_ones INT NOT NULL DEFAULT 0 CHECK (plus_ones >= 0 AND plus_ones <= 10),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (event_id, user_id)
);

-- Missed-call voice/video notes
CREATE TABLE IF NOT EXISTS missed_call_notes (
    id UUID PRIMARY KEY,
    call_id UUID NOT NULL REFERENCES call_sessions (id) ON DELETE CASCADE,
    sender_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    kind TEXT NOT NULL CHECK (kind IN ('voice', 'video')),
    media_id UUID NULL REFERENCES media_objects (id),
    body TEXT NOT NULL DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS missed_call_notes_call_idx ON missed_call_notes (call_id);

-- Call link join notifications log
CREATE TABLE IF NOT EXISTS call_link_joins (
    id UUID PRIMARY KEY,
    call_id UUID NOT NULL REFERENCES call_sessions (id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    joined_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- User custom stickers (avatar / animated maker lite — static image URL)
CREATE TABLE IF NOT EXISTS user_stickers (
    id UUID PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    emoji TEXT NOT NULL DEFAULT '',
    media_id UUID NULL REFERENCES media_objects (id),
    image_url TEXT NOT NULL DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS user_stickers_user_idx ON user_stickers (user_id, created_at DESC);

-- Chat export jobs (cross-platform transfer lite)
CREATE TABLE IF NOT EXISTS chat_exports (
    id UUID PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    conversation_id UUID NOT NULL REFERENCES conversations (id) ON DELETE CASCADE,
    status TEXT NOT NULL DEFAULT 'ready'
        CHECK (status IN ('pending', 'ready', 'failed')),
    payload JSONB NOT NULL DEFAULT '{}',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

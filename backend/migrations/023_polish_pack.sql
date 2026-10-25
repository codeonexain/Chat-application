-- UX polish pack: restricted chat, richer themes, transfer sessions,
-- highlights, sticker maker metadata, view-once open tracking.

-- Advanced / restricted chat privacy (per conversation, set by any member for their view + chat-wide flags for owners)
CREATE TABLE IF NOT EXISTS conversation_privacy (
    conversation_id UUID PRIMARY KEY REFERENCES conversations (id) ON DELETE CASCADE,
    restricted BOOLEAN NOT NULL DEFAULT FALSE,
    block_export BOOLEAN NOT NULL DEFAULT FALSE,
    block_linked_devices BOOLEAN NOT NULL DEFAULT FALSE,
    disable_ai BOOLEAN NOT NULL DEFAULT FALSE,
    prevent_gallery_save BOOLEAN NOT NULL DEFAULT FALSE,
    updated_by UUID NULL REFERENCES users (id) ON DELETE SET NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Richer theme presets (server catalog) + user selection already in conversation_themes
CREATE TABLE IF NOT EXISTS theme_presets (
    key TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    wallpaper_url TEXT NOT NULL DEFAULT '',
    bubble_mine TEXT NOT NULL DEFAULT '',
    bubble_theirs TEXT NOT NULL DEFAULT '',
    accent TEXT NOT NULL DEFAULT '',
    pattern TEXT NOT NULL DEFAULT 'solid'
);

INSERT INTO theme_presets (key, name, wallpaper_url, bubble_mine, bubble_theirs, accent, pattern) VALUES
    ('default', 'Default', '', '#FFE8E2', '#FFFFFF', '#E85A3C', 'solid'),
    ('dusk', 'Dusk', '', '#3D2C4A', '#2A2433', '#C9A0DC', 'gradient'),
    ('paper', 'Paper', '', '#F4EDE4', '#FFFFFF', '#8B6914', 'grain'),
    ('ocean', 'Ocean', '', '#D6F0FF', '#FFFFFF', '#1E88A8', 'waves'),
    ('forest', 'Forest', '', '#E4F2E7', '#FFFFFF', '#2F6B3A', 'leaves'),
    ('midnight', 'Midnight', '', '#1A2332', '#121820', '#5B8DEF', 'stars'),
    ('coral', 'Coral reef', '', '#FFD9D0', '#FFF5F2', '#E85A3C', 'dots'),
    ('slate', 'Slate', '', '#E8ECF1', '#FFFFFF', '#4A5568', 'grid')
ON CONFLICT (key) DO NOTHING;

ALTER TABLE conversation_themes
    ADD COLUMN IF NOT EXISTS bubble_mine TEXT NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS bubble_theirs TEXT NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS accent TEXT NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS pattern TEXT NOT NULL DEFAULT '';

-- Cross-platform transfer packages (export → redeem code on another device/install)
CREATE TABLE IF NOT EXISTS transfer_packages (
    id UUID PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    code_hash TEXT NOT NULL,
    code_hint TEXT NOT NULL DEFAULT '',
    payload JSONB NOT NULL DEFAULT '{}',
    status TEXT NOT NULL DEFAULT 'ready'
        CHECK (status IN ('ready', 'redeemed', 'expired', 'failed')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    expires_at TIMESTAMPTZ NOT NULL,
    redeemed_at TIMESTAMPTZ NULL,
    redeemed_by_device TEXT NOT NULL DEFAULT ''
);
CREATE UNIQUE INDEX IF NOT EXISTS transfer_packages_code_hash_uidx
    ON transfer_packages (code_hash) WHERE status = 'ready';
CREATE INDEX IF NOT EXISTS transfer_packages_user_idx ON transfer_packages (user_id);

-- Group chat highlights (pin important messages to a strip)
CREATE TABLE IF NOT EXISTS conversation_highlights (
    id UUID PRIMARY KEY,
    conversation_id UUID NOT NULL REFERENCES conversations (id) ON DELETE CASCADE,
    message_id UUID NOT NULL REFERENCES messages (id) ON DELETE CASCADE,
    created_by UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    note TEXT NOT NULL DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (conversation_id, message_id)
);
CREATE INDEX IF NOT EXISTS conversation_highlights_conv_idx
    ON conversation_highlights (conversation_id, created_at DESC);

-- View-once opens (viewer tracking before clear)
CREATE TABLE IF NOT EXISTS view_once_opens (
    message_id UUID NOT NULL REFERENCES messages (id) ON DELETE CASCADE,
    viewer_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    opened_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (message_id, viewer_id)
);

-- Sticker maker: animated / avatar sticker drafts
CREATE TABLE IF NOT EXISTS sticker_maker_items (
    id UUID PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    kind TEXT NOT NULL DEFAULT 'static'
        CHECK (kind IN ('static', 'animated', 'avatar')),
    source_media_id UUID NULL REFERENCES media_objects (id),
    result_media_id UUID NULL REFERENCES media_objects (id),
    image_url TEXT NOT NULL DEFAULT '',
    emoji TEXT NOT NULL DEFAULT '✨',
    frames INT NOT NULL DEFAULT 1,
    status TEXT NOT NULL DEFAULT 'ready'
        CHECK (status IN ('processing', 'ready', 'failed')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS sticker_maker_user_idx
    ON sticker_maker_items (user_id, created_at DESC);

-- Missed-call notes: allow richer duration metadata
ALTER TABLE missed_call_notes
    ADD COLUMN IF NOT EXISTS duration_ms INT NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS transcript TEXT NOT NULL DEFAULT '';

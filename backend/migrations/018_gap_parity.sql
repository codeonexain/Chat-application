-- Gap parity: communities, stickers, device-link codes (QR lite).

CREATE TABLE IF NOT EXISTS communities (
    id UUID PRIMARY KEY,
    name TEXT NOT NULL,
    description TEXT NOT NULL DEFAULT '',
    owner_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS community_members (
    community_id UUID NOT NULL REFERENCES communities (id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    role TEXT NOT NULL DEFAULT 'member'
        CHECK (role IN ('owner', 'admin', 'member')),
    joined_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (community_id, user_id)
);

CREATE INDEX IF NOT EXISTS community_members_user_idx
    ON community_members (user_id);

CREATE TABLE IF NOT EXISTS community_groups (
    community_id UUID NOT NULL REFERENCES communities (id) ON DELETE CASCADE,
    conversation_id UUID NOT NULL REFERENCES conversations (id) ON DELETE CASCADE,
    added_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (community_id, conversation_id)
);

CREATE TABLE IF NOT EXISTS sticker_packs (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    publisher TEXT NOT NULL DEFAULT 'Relay',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS stickers (
    id TEXT PRIMARY KEY,
    pack_id TEXT NOT NULL REFERENCES sticker_packs (id) ON DELETE CASCADE,
    emoji TEXT NOT NULL,
    sort_order INT NOT NULL DEFAULT 0
);

CREATE INDEX IF NOT EXISTS stickers_pack_idx ON stickers (pack_id, sort_order);

CREATE TABLE IF NOT EXISTS device_link_codes (
    code TEXT PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    created_by_device_id UUID REFERENCES devices (id) ON DELETE SET NULL,
    expires_at TIMESTAMPTZ NOT NULL,
    consumed_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS device_link_codes_user_idx
    ON device_link_codes (user_id);

INSERT INTO sticker_packs (id, name, publisher)
VALUES ('relay-classic', 'Relay Classic', 'Relay')
ON CONFLICT (id) DO NOTHING;

INSERT INTO stickers (id, pack_id, emoji, sort_order) VALUES
    ('relay-classic-1', 'relay-classic', '👋', 1),
    ('relay-classic-2', 'relay-classic', '🔥', 2),
    ('relay-classic-3', 'relay-classic', '😂', 3),
    ('relay-classic-4', 'relay-classic', '❤️', 4),
    ('relay-classic-5', 'relay-classic', '👍', 5),
    ('relay-classic-6', 'relay-classic', '🎉', 6),
    ('relay-classic-7', 'relay-classic', '😎', 7),
    ('relay-classic-8', 'relay-classic', '🙏', 8),
    ('relay-classic-9', 'relay-classic', '💯', 9),
    ('relay-classic-10', 'relay-classic', '🚀', 10),
    ('relay-classic-11', 'relay-classic', '😅', 11),
    ('relay-classic-12', 'relay-classic', '🤝', 12)
ON CONFLICT (id) DO NOTHING;

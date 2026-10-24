-- Phase 5: media quota, dedupe index, link previews.

ALTER TABLE users
    ADD COLUMN IF NOT EXISTS media_bytes_used BIGINT NOT NULL DEFAULT 0;

CREATE UNIQUE INDEX IF NOT EXISTS media_objects_owner_sha256_uidx
    ON media_objects (owner_user_id, sha256)
    WHERE sha256 IS NOT NULL AND status IN ('uploaded', 'attached');

CREATE TABLE IF NOT EXISTS link_previews (
    id UUID PRIMARY KEY,
    url_hash TEXT NOT NULL,
    canonical_url TEXT NOT NULL,
    title TEXT NOT NULL DEFAULT '',
    description TEXT NOT NULL DEFAULT '',
    image_url TEXT NOT NULL DEFAULT '',
    status TEXT NOT NULL DEFAULT 'ok',
    fetched_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    expires_at TIMESTAMPTZ NOT NULL,
    CONSTRAINT link_preview_status_check CHECK (status IN ('ok', 'failed', 'blocked'))
);

CREATE UNIQUE INDEX IF NOT EXISTS link_previews_url_hash_uidx ON link_previews (url_hash);

ALTER TABLE messages
    ADD COLUMN IF NOT EXISTS link_preview_id UUID NULL REFERENCES link_previews(id);

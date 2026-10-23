-- Phase 1: email/password auth, devices, refresh families, privacy, blocks, deletion grace.

ALTER TABLE users
    ADD COLUMN IF NOT EXISTS status TEXT NOT NULL DEFAULT 'active',
    ADD COLUMN IF NOT EXISTS locale TEXT NOT NULL DEFAULT 'en',
    ADD COLUMN IF NOT EXISTS timezone TEXT NOT NULL DEFAULT 'UTC',
    ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ NULL,
    ADD COLUMN IF NOT EXISTS deletion_grace_until TIMESTAMPTZ NULL;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint WHERE conname = 'users_status_check'
    ) THEN
        ALTER TABLE users
            ADD CONSTRAINT users_status_check
            CHECK (status IN ('active', 'banned', 'pending_deletion', 'deleted'));
    END IF;
END $$;

CREATE TABLE IF NOT EXISTS user_profiles (
    user_id       UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    display_name  TEXT NOT NULL,
    about         TEXT NOT NULL DEFAULT '',
    avatar_url    TEXT NULL,
    updated_at    TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS privacy_settings (
    user_id                 UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    last_seen_visibility    TEXT NOT NULL DEFAULT 'everyone',
    read_receipts_enabled   BOOLEAN NOT NULL DEFAULT TRUE,
    profile_photo_visibility TEXT NOT NULL DEFAULT 'everyone',
    add_permission          TEXT NOT NULL DEFAULT 'everyone',
    updated_at              TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT privacy_last_seen_check CHECK (last_seen_visibility IN ('everyone', 'contacts', 'nobody')),
    CONSTRAINT privacy_photo_check CHECK (profile_photo_visibility IN ('everyone', 'contacts', 'nobody')),
    CONSTRAINT privacy_add_check CHECK (add_permission IN ('everyone', 'contacts'))
);

CREATE TABLE IF NOT EXISTS devices (
    id           UUID PRIMARY KEY,
    user_id      UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    platform     TEXT NOT NULL DEFAULT 'unknown',
    device_name  TEXT NOT NULL DEFAULT 'Device',
    app_version  TEXT NOT NULL DEFAULT '',
    status       TEXT NOT NULL DEFAULT 'active',
    last_seen_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    revoked_at   TIMESTAMPTZ NULL,
    CONSTRAINT devices_status_check CHECK (status IN ('active', 'revoked'))
);

CREATE INDEX IF NOT EXISTS idx_devices_user_active
    ON devices (user_id)
    WHERE status = 'active';

CREATE TABLE IF NOT EXISTS refresh_tokens (
    id          UUID PRIMARY KEY,
    user_id     UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    device_id   UUID NOT NULL REFERENCES devices(id) ON DELETE CASCADE,
    family_id   UUID NOT NULL,
    token_hash  TEXT NOT NULL UNIQUE,
    expires_at  TIMESTAMPTZ NOT NULL,
    revoked_at  TIMESTAMPTZ NULL,
    replaced_by UUID NULL,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_refresh_tokens_family ON refresh_tokens (family_id);
CREATE INDEX IF NOT EXISTS idx_refresh_tokens_device ON refresh_tokens (device_id);

CREATE TABLE IF NOT EXISTS blocks (
    blocker_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    blocked_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (blocker_id, blocked_id),
    CONSTRAINT blocks_no_self CHECK (blocker_id <> blocked_id)
);

CREATE TABLE IF NOT EXISTS account_erasure_jobs (
    id         UUID PRIMARY KEY,
    user_id    UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    status     TEXT NOT NULL DEFAULT 'scheduled',
    run_after  TIMESTAMPTZ NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT erasure_status_check CHECK (status IN ('scheduled', 'running', 'done', 'cancelled'))
);

CREATE INDEX IF NOT EXISTS idx_erasure_run_after ON account_erasure_jobs (run_after)
    WHERE status = 'scheduled';

-- Backfill profiles/privacy for any existing users.
INSERT INTO user_profiles (user_id, display_name, about)
SELECT id, display_name, bio FROM users
ON CONFLICT (user_id) DO NOTHING;

INSERT INTO privacy_settings (user_id)
SELECT id FROM users
ON CONFLICT (user_id) DO NOTHING;

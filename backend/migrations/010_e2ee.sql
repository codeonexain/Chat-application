-- Phase 3: device key bundles + one-time prekeys (opaque bytes as base64 text).

CREATE TABLE IF NOT EXISTS device_key_bundles (
    device_id UUID PRIMARY KEY REFERENCES devices(id) ON DELETE CASCADE,
    identity_key TEXT NOT NULL,
    signed_prekey_id INT NOT NULL,
    signed_prekey TEXT NOT NULL,
    signed_prekey_sig TEXT NOT NULL,
    registration_id INT NOT NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS one_time_prekeys (
    device_id UUID NOT NULL REFERENCES devices(id) ON DELETE CASCADE,
    key_id INT NOT NULL,
    public_key TEXT NOT NULL,
    consumed_at TIMESTAMPTZ NULL,
    PRIMARY KEY (device_id, key_id)
);

CREATE TABLE IF NOT EXISTS safety_number_acks (
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    peer_user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    fingerprint TEXT NOT NULL,
    acked_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (user_id, peer_user_id)
);

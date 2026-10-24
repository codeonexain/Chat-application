# Phase 3 — End-to-end encryption

**Status:** Server + Flutter Signal client (libsignal_protocol_dart) landed on API `0.6.0`.

## Server

- Opaque `messages.envelope` BYTEA; plaintext `body` cleared when envelope present.
- `conversations.e2ee_required` — reject plaintext-only sends when true.
- Key bundles / OTKs / `GET .../key-bundles/encrypt` (consumes OTKs per device).
- `device.key_change` fan-out to chat peers; `keys.prekeys.low` watermark.
- Safety-number ack API.
- Encrypted backup blobs: create / upload / download / list / latest (MinIO).
- Migration: `013_e2ee_p3.sql`.

## Flutter

- `libsignal_protocol_dart` identity, signed prekey, 100 OTKs; persisted in SharedPreferences.
- Send path: encrypt for all peer devices → base64 envelope → empty body.
- Receive path: decrypt matching `dest_registration_id` part; show lock placeholder on failure.
- Session bootstrap installs real keys (no more random stub bytes).

## Still later

- Group sender keys.
- Encrypted media before upload.
- Multi-device sender sync (encrypt to own other devices).
- Backup UI (passphrase → encrypt store → PUT `/v1/backups`).
- Force `e2ee_required` default for new directs once both sides have keys.

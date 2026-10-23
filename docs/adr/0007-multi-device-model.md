# ADR 0007 — Multi-device model

Status: Proposed  
Date: 2026-10-24

## Context

Users expect phone + desktop + web. E2EE requires per-device keys. Sessions and push tokens are device-scoped.

## Decision

- **Account** (user) owns many **devices**.
- Device record: `id`, `user_id`, `platform`, `app_version`, `name`, `last_seen_at`, `push_token`, `status` (`active|revoked`), created at login/OTP verify.
- Auth: access token embeds `user_id` + `device_id`; refresh token family is **per device**.
- Logout revokes one device; logout-all revokes all refresh families and closes WS.
- Message fan-out targets all **active** devices of each recipient (and sender’s other devices for multi-device sync).
- Linked devices (desktop) use the same OTP/device-link flow with a short-lived pairing code (Phase 1 detail).

### Limits

- Soft cap: 10 active devices per account (configurable); oldest inactive revoked first with notice event.

## Consequences

- Every send path enumerates devices; cache device lists in Redis with invalidation on change.
- Stolen refresh reuse → revoke entire device family (Phase 1).
- Key change when a new device appears is a security UX event (Phase 3).

## Alternatives considered

- **Single device only:** rejects product requirement.
- **Shared identity key across devices:** weaker security, rejected.

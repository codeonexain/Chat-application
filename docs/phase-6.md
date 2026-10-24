# Phase 6 — Push and delivery reliability

**Status:** Product slice on API `1.0.0` (migration `016_push_p6.sql`).

## Server

- **Providers:** FCM HTTP v1 when `FCM_PROJECT_ID` + `FCM_CREDENTIALS_JSON` (service account path) are set; APNs JWT when `APNS_KEY_ID`, `APNS_TEAM_ID`, `APNS_BUNDLE_ID`, `APNS_KEY_P8` (+ optional `APNS_SANDBOX`); otherwise LogSender.
- **Jobs:** `notifyOffline` publishes generic E2EE-safe payloads (`title=Relay`, `body=New message`, `collapse_key=conversation_id`). Skips muted chats and **quiet hours**.
- **Worker:** multi-provider router; deletes tokens only on `ErrInvalidToken`; transient failures → `push_jobs` with backoff; after 5 attempts → `dlq`. Stale tokens (>90d) purged on ticker.
- **Quiet hours:** `privacy_settings.quiet_hours_*` (default window 22:00–08:00); evaluated in `users.timezone` or UTC.
- **API:** `POST/DELETE /v1/push/tokens`.

## Flutter

- Bootstrap registers stable `relay-dev-{deviceId}` (placeholder until Firebase Messaging is configured).
- Sign-out calls `DELETE /v1/push/tokens` before logout.
- Settings: Quiet hours toggle.

## Real device wiring

```
FCM_PROJECT_ID=...
FCM_CREDENTIALS_JSON=/path/to/sa.json
APNS_KEY_ID=...
APNS_TEAM_ID=...
APNS_BUNDLE_ID=...
APNS_KEY_P8=/path/to/AuthKey.p8
APNS_SANDBOX=true   # optional
```

Replace the Flutter placeholder token with `firebase_messaging` / APNs device token when shipping store builds.

## Out of scope

Web Push VAPID, rich reply actions, full Phase Gate load/chaos tests.

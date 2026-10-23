# Phase 2 — Contacts & 1:1 messaging

## Backend

- Contact discovery via **email hashes** (SHA-256 of lowercased email)
- Direct conversations with monotonic `seq`
- Idempotent send on `(sender_device_id, client_message_id)`
- Delivery + read receipts, edit, delete-for-everyone (15m window)
- Reactions, typing events, cursor sync
- WebSocket: ticket auth + `message.send` / receipts / typing
- Swagger: `/docs` (OpenAPI 0.3.0)

## App (Flutter)

Phase 0/1 wired to Go API:

- `AppConfig.apiBase` (Android emulator → `10.0.2.2:8080`)
- Remote signup/signin/refresh/logout
- Profile + privacy + device list in Settings
- Inbox + new chat by email + send/list messages via REST

```bash
# terminal 1
cd backend && go run ./cmd/api

# terminal 2
cd app && flutter run
# or: flutter run --dart-define=API_BASE=http://YOUR_LAN_IP:8080
```

Create two accounts, open New chat, enter the other email, send messages.

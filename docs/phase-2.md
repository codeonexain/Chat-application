# Phase 2 — Contacts & 1:1 messaging

## Backend

- Contact discovery via **email hashes** (SHA-256 of lowercased email)
- Direct conversations with monotonic `seq`
- Idempotent send on `(sender_device_id, client_message_id)`
- Delivery + read receipts, edit, delete-for-everyone (15m window)
- **Delete-for-me** via `message_hides` (`DELETE /v1/messages/{id}?scope=me`)
- Read fan-out gated by `privacy_settings.read_receipts_enabled`
- Sender list includes `delivery_state` (`sent|delivered|read`)
- Reactions, typing events, cursor sync
- WebSocket: ticket auth + `message.send` / receipts / typing
- Swagger: `/docs` (OpenAPI 0.3.1)

## App (Flutter) — Phase 2A

- Inbox + new chat by email + send/list messages via REST
- Long-press: edit, delete for me, delete for everyone (15m)
- Delivery ticks on own messages (`sent` / `delivered` / `read`)
- Open chat → mark peer messages delivered + conversation read
- Pull-to-refresh / refresh button to update ticks

```bash
# terminal 1
cd backend && go run ./cmd/api

# terminal 2
cd app && flutter run
# or: flutter run --dart-define=API_BASE=http://YOUR_LAN_IP:8080
```

Create two accounts, open New chat, enter the other email, send messages.
Long-press a bubble for delete / edit.

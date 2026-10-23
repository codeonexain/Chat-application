# Phase 2 Report

**Date:** 2026-10-24

## Backend shipped

Migration `003_messaging`, chat repo/service, REST messaging + sync + discover, WebSocket ticket channel, OpenAPI 0.3.0 + `/docs`.

## App shipped

Flutter client talks to Go API for auth (P0/P1) and messaging (P2): session tokens, profile/privacy/devices, inbox, email discover → direct chat, send/list.

## Tests

- `go test ./internal/service` — auth + messaging integration on Neon
- `flutter analyze` — no issues

## How to run

```bash
cd backend && go run ./cmd/api
cd app && flutter run
```

## Known limits

- App uses REST for send (WS client not required for MVP UX); WS server is ready for later polish.
- Presence typing TTL needs Redis (`REQUIRE_REDIS=true`) for multi-node; single-node hub fan-out works without it.
- Plaintext bodies until Phase 3 E2EE.

## Next

Await **`start phase 3`** (E2EE) or app WS live updates.

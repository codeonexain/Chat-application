# Relay

WhatsApp-shaped messenger monorepo: **Flutter client** + **Go API**.  
Identity is **email** (password + email OTP) — no phone number login.

**Repository:** [github.com/Prism-x-inc/ChatApplication](https://github.com/Prism-x-inc/ChatApplication)

| | |
| --- | --- |
| **API** | `1.7.0` |
| **Migrations** | `001` → `023` |
| **Clients** | Android / iOS / desktop / web (Flutter) |

```
app/          Flutter client (Provider, WebRTC, Signal-style E2EE path)
backend/      Go API (Chi, pgx, WS hub)
docs/         PLAN, ADRs, phase notes, FEATURES inventory
```

---

## What’s in the product

**Core:** 1:1 & groups, receipts, edit/delete, reactions, star/forward, polls, disappearing messages, media & voice notes, stickers/GIF, search, mute/pin/archive.

**Realtime & security:** WebSockets, push token path (FCM when configured), Signal-style E2EE keys/envelopes + encrypted backup, linked devices (code + camera QR).

**Updates & social:** Status (incl. music field), Channels (posts + reactions), Communities (groups, announcements, events).

**Calls:** 1:1 voice/video (WebRTC), group calls, call links, voice rooms, scheduled calls, missed-call notes.

**Organization:** Chat lists, broadcast lists, scheduled messages, dual local accounts, companion sync cursor.

**Polish (medium slice):** Message info / edit history, view-once & albums, location & contact cards, per-chat themes, storage stats, chat export, on-device translate stub.

Full matrix (API ↔ Flutter ↔ where in UI): [`docs/FEATURES.md`](docs/FEATURES.md).

**Intentionally out:** phone OTP / usernames, Meta AI, Business/payments, full Meta-scale multi-device history sync.

---

## Quick start

### 1. Infra + API

```bash
cd backend
cp .env.example .env          # if present
docker compose up -d          # Postgres, Redis, NATS, MinIO
go mod tidy
go run ./cmd/migrate          # through 023
go run ./cmd/seed             # optional demo data
go run ./cmd/api              # :8080
```

Useful endpoints:

| Endpoint | Purpose |
| --- | --- |
| `GET /healthz` | Liveness |
| `GET /readyz` | Readiness |
| `GET /v1/meta` | `version` / env (`1.7.0`) |
| `GET /openapi.yaml` | Spec |
| `GET /docs` | Swagger UI |

More backend detail: [`backend/README.md`](backend/README.md).

### 2. Flutter app

```bash
cd app
flutter pub get
flutter run
# optional:
# flutter run --dart-define=API_BASE=http://192.168.x.x:8080
```

Default API base: `http://localhost:8080` (Android emulator: `http://10.0.2.2:8080`). See `app/lib/core/config.dart`.

---

## Auth

- Email + password signup / signin  
- Email OTP signup / signin (dev: OTP logged when SMTP unset)  
- Password change / forgot / reset  
- Device link code + QR scan  

Phone OTP is not part of this product.

---

## Docs map

| Doc | Contents |
| --- | --- |
| [`docs/FEATURES.md`](docs/FEATURES.md) | Implemented & integrated feature inventory |
| [`docs/PLAN.md`](docs/PLAN.md) | Original phased backend plan |
| [`docs/adr/`](docs/adr/) | Architecture decisions |
| [`docs/phase-*.md`](docs/) | Phase / slice write-ups (incl. high- & medium-impact) |
| [`backend/openapi/openapi.yaml`](backend/openapi/openapi.yaml) | HTTP contract |

Recent slices: `phase-high-impact.md` (021 / 1.5), `phase-medium-impact.md` (022 / 1.6), `phase-polish.md` (023 / 1.7).

---

## Tests

```bash
# Backend
cd backend && go test ./...

# Flutter
cd app && flutter analyze && flutter test
```

Integration tests that hit Postgres need `docker compose up` first.

---

## Stack

| Layer | Tech |
| --- | --- |
| Client | Flutter, Provider, `flutter_webrtc`, shared_preferences |
| API | Go 1.22+, Chi, gorilla/websocket, pgx |
| Data | PostgreSQL 16 |
| Optional | Redis, NATS JetStream, MinIO |
| Push | FCM when Firebase / dart-defines configured; else `relay-dev-*` |

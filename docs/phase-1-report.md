# Phase 1 Report

**Date:** 2026-10-24  
**DB:** Neon Postgres (DSN in `backend/.env`, not committed)

## Shipped

- Email/password signup & signin (argon2id)
- JWT access + rotating refresh with reuse → family revoke
- Devices, logout / logout-all
- Profile + privacy settings
- Blocks
- Account deletion grace + erasure job row
- Migration `002_auth.sql` (+ down)
- OpenAPI 0.2.0 + Swagger UI at `/docs`
- Optional Redis/NATS/MinIO so Neon-only boot works

## Tests

`go test ./... -count=1` — **green**

| Area | Coverage |
|---|---|
| password argon2 | unit |
| JWT / refresh hash | unit |
| signup/signin/refresh reuse | Neon integration |
| invalid credentials | Neon integration |
| profile/privacy/blocks | Neon integration |
| logout + delete account | Neon integration |
| Phase 0 HTTP middleware | still green |

## Gate notes

- Migrations applied to Neon successfully.
- Swagger updated (`openapi/openapi.yaml`, `/docs`).
- **Rotate the Neon password** — it was pasted in chat; `.env` is gitignored but chat history is not.

## Run

```bash
cd backend
go run ./cmd/migrate
go run ./cmd/api
# open http://localhost:8080/docs
```

## Next

Await **`start phase 2`** (contacts + 1:1 messaging).

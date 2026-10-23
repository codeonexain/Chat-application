# Phase 1 — Identity, auth, devices

**Status:** Implemented  
**Auth:** email + password (argon2id)  
**DB:** Neon Postgres via `POSTGRES_DSN`

## Endpoints

| Method | Path | Auth |
|---|---|---|
| POST | `/v1/auth/signup` | no |
| POST | `/v1/auth/signin` | no |
| POST | `/v1/auth/token/refresh` | no |
| POST | `/v1/auth/logout` | bearer |
| POST | `/v1/auth/logout-all` | bearer |
| DELETE | `/v1/account` | bearer |
| GET/PATCH | `/v1/me/profile` | bearer |
| GET/PATCH | `/v1/me/privacy` | bearer |
| GET | `/v1/devices` | bearer |
| DELETE | `/v1/devices/{id}` | bearer |
| GET/POST | `/v1/blocks` | bearer |
| DELETE | `/v1/blocks/{userId}` | bearer |

Swagger UI: `http://localhost:8080/docs`  
OpenAPI: `http://localhost:8080/openapi.yaml`

## Run

```bash
cd backend
# POSTGRES_DSN in .env (Neon)
go run ./cmd/migrate
go run ./cmd/api
go test ./...
```

Optional deps (`REQUIRE_REDIS/NATS/MINIO=false`) so Neon-only boot works for auth.

## Security notes

- Access JWT (15m) + rotating refresh with reuse → family revoke
- Password argon2id
- Enumeration-resistant sign-in errors
- Never commit `.env` (Neon credentials)

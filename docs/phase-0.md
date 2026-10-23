# Phase 0 — Foundations (Go)

**Status:** Implemented  
**Stack amendment:** Go (ADR 0009), email/password auth deferred to Phase 1.

## What shipped

- Env config with fail-fast validation (`internal/config`)
- Structured JSON logging + PII redaction (`internal/platform/logx`)
- Typed API errors, no stacks to clients (`internal/platform/apperr`)
- Middleware: request ID, recover, security headers, CORS allow-list, body limit, access log, rate limit
- `/healthz`, `/readyz` (postgres/redis/nats/minio + draining), `/v1/meta`, `/openapi.yaml`
- Graceful shutdown (SIGINT/SIGTERM → draining → `Server.Shutdown`)
- Docker Compose: Postgres, Redis, NATS JetStream, MinIO
- Migration runner + `001_init.sql` / `.down.sql`
- Seed command (phase marker)
- OpenAPI 3 spec
- Unit/handler tests; optional migrate integration via `TEST_POSTGRES_DSN`
- GitHub Actions `backend-ci`
- `.cursor/rules/backend-dod.mdc`

## How to run

```bash
cd backend
cp .env.example .env   # if needed
docker compose up -d
go mod tidy
go run ./cmd/migrate
go run ./cmd/seed
go run ./cmd/api
```

Probes:
- `GET http://localhost:8080/healthz`
- `GET http://localhost:8080/readyz`
- `GET http://localhost:8080/v1/meta`
- `GET http://localhost:8080/openapi.yaml`

## Known limits

- Rate limiter is in-memory per process (Redis-backed limiter in a later phase).
- CI migrate job does not start NATS/MinIO; API boot requires full compose locally.
- Auth/chat packages from the earlier scaffold remain in the tree but **routes are not mounted** until Phase 1/2.
- Go must be installed locally (`winget install GoLang.Go`).

## Rollback

- `migrations/001_init.down.sql` drops Phase 0 domain tables.
- Compose: `docker compose down` (add `-v` to wipe volumes).
- Revert this phase by reverting the `backend/` Phase 0 commits.

## Edge cases covered

| Case | Evidence |
|---|---|
| Missing/malformed env | `config_test.go` |
| Readiness fail / draining | `health_test.go`, `router_test.go` |
| Rate limit | `router_test.go` / `limiter_test.go` |
| CORS allow-list | `router_test.go` |
| Security headers + request id | `router_test.go` |
| Error shape | rate limit assertion on `RATE_LIMITED` |
| Migration idempotent | `migrate_test.go` (integration) |
| PII redaction helper | `logx_test.go` |

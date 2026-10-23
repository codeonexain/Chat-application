# Relay Backend (Go)

Phase 0 foundations are live. Auth (email/password) is Phase 1.

## Quick start

```bash
cp .env.example .env
docker compose up -d
go mod tidy
go run ./cmd/migrate
go run ./cmd/seed
go run ./cmd/api
```

| Endpoint | Purpose |
|---|---|
| `GET /healthz` | liveness |
| `GET /readyz` | readiness (postgres, redis, nats, minio) |
| `GET /v1/meta` | version / phase |
| `GET /openapi.yaml` | OpenAPI spec |

## Layout

```
cmd/api|worker|migrate|seed
internal/config|httpapi|domain|repository|service
internal/platform/{postgres,redis,queue,logx,apperr,health,ratelimit,migrate}
openapi/
migrations/
```

## Tests

```bash
go test ./...
# with compose up:
make test-integration
```

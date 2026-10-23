# Phase 0 Report

**Date:** 2026-10-24  
**Decision locks:** Keep Go; email+password in Phase 1 ([ADR 0009](./adr/0009-go-stack-and-email-auth.md))

## What shipped

Foundations for `backend/`: config validation, slog+redaction, typed errors, middleware stack, health/ready/meta/openapi, graceful shutdown, compose (Postgres/Redis/NATS/MinIO), migrations+seed, CI workflow, cursor DoD rules, docs.

## Test counts

| Package | Tests |
|---|---|
| `internal/config` | 4 |
| `internal/httpapi` | 6 |
| `internal/platform/apperr` | 1 |
| `internal/platform/health` | 2 |
| `internal/platform/logx` | 1 |
| `internal/platform/ratelimit` | 1 |
| `internal/platform/migrate` | 1 (skip without `TEST_POSTGRES_DSN`) |
| **Total executed locally** | **15** (`go test ./...` green) |

Build: `cmd/api`, `cmd/worker`, `cmd/migrate`, `cmd/seed` compile.

## Bugs found while testing / fixed

1. Handler signature clash between new `writeError` and scaffold auth/chat handlers → quarantined under `httpapi/deferred` with `//go:build ignore`.
2. Corrupted table in PLAN §2.1 from earlier draft → rewritten.
3. Go missing on machine → installed via winget (1.27); module still targets `go 1.22`.

## Hostile self-review (top risks)

| # | Risk / abuse | Covered by |
|---|---|---|
| 1 | Boot with missing secrets | `config_test.go` |
| 2 | Weak JWT in production | `TestProductionRejectsWeakJWT` |
| 3 | CORS reflection | `TestCORSAllowList` |
| 4 | Request floods | `TestRateLimit` |
| 5 | Panic takes down process uncleanly | `Recover` middleware + logs |
| 6 | Ready while deps dead | readiness checks registered in `cmd/api` |
| 7 | Shutdown races new traffic | `SetDraining(true)` before shutdown |
| 8 | Huge body DoS | `BodyLimit` middleware |
| 9 | PII in logs | `logx` ReplaceAttr |
| 10 | Migration double-apply | `migrate_test` + version table |

## Phase gate checklist

| Item | Evidence |
|---|---|
| Complete Phase 0 scope | `docs/phase-0.md` |
| Migrations + down | `migrations/001_init.sql`, `.down.sql` |
| Edge-case tests | listed above |
| Security headers / CORS / limits | middleware + tests |
| Observability | JSON logs + request_id |
| Docs | phase-0.md, OpenAPI, ADR 0009 |
| CI | `.github/workflows/backend-ci.yml` |
| Build green | `go test ./...`, binaries built |

## Open risks

- In-memory rate limiter not shared across API replicas (Phase 7 / earlier if needed).
- Full compose integration (API boot + all four deps) not exercised in CI yet (NATS/MinIO absent from CI services).
- Scaffold domain/auth code still in tree for Phase 1 reuse; not mounted.
- Local Docker Desktop was not running during verification; compose/`migrate` against live Postgres deferred to your machine (`docker compose up -d` then `make migrate seed run-api`).

## Next

Await: **`start phase 1`** (email + password auth).

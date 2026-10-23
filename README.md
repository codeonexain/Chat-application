# Relay

Monorepo for the Relay chat product.

```
app/        Flutter client
backend/    Go API (Phase 0 foundations)
docs/       PLAN, ADRs, phase reports
```

## Decisions

- Backend: **Go** (not Node) — see `docs/adr/0009-go-stack-and-email-auth.md`
- Auth (Phase 1): **email + password**

## Backend (Phase 0)

```bash
cd backend
docker compose up -d
go mod tidy
go run ./cmd/migrate
go run ./cmd/seed
go run ./cmd/api
```

See `docs/phase-0.md` and `docs/phase-0-report.md`.

## App

```bash
cd app
flutter pub get
flutter run
```

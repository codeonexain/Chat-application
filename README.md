# Relay

Monorepo for the Relay chat product.

```
Chat application/
  app/        Flutter client
  backend/    Go API (Postgres + Redis + NATS + WebSockets)
```

## App

```bash
cd app
flutter pub get
flutter run
```

## Backend

```bash
cd backend
cp .env.example .env
docker compose up -d
go mod tidy
go run ./cmd/migrate
go run ./cmd/api
```

See `backend/README.md` for details.

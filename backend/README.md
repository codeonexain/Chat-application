# Relay Backend

Go API for Relay chat.

| Piece | Role |
|---|---|
| PostgreSQL | durable users, conversations, messages |
| Redis | live presence / typing / ephemeral state |
| NATS JetStream | background jobs (delivery hooks, push, indexing) |
| WebSockets | realtime fan-out to connected clients |

## Layout

```
backend/
  cmd/
    api/        HTTP + WebSocket server
    worker/     NATS consumers
    migrate/    applies SQL migrations
  internal/
    config/
    domain/
    httpapi/    routes + handlers + ws
    platform/
      postgres/
      redis/
      queue/    NATS
    realtime/   hub + presence
    repository/
    service/
  migrations/
  docker-compose.yml
```

## Quick start

```bash
cp .env.example .env
docker compose up -d
go mod tidy
go run ./cmd/migrate
go run ./cmd/api
# other terminal
go run ./cmd/worker
```

- Health: `GET http://localhost:8080/healthz`
- WebSocket: `ws://localhost:8080/ws?user_id=<uuid>`

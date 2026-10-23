# ADR 0004 — Realtime fan-out across multiple servers

Status: Proposed  
Date: 2026-10-24

## Context

WebSocket connections stick to individual Node processes. Recipients may be connected to other instances.

## Decision

**Stateless WS nodes + Redis pub/sub (MVP) → Redis Streams (Phase 7 hardening).**

```
Client → WS node A → persist Postgres → publish Redis channel `user:{id}`
                                         ↘ push job (BullMQ) if no active sockets
Other WS nodes subscribed to relevant channels → local socket write
```

### Subscription model

- Each WS node maintains local `deviceId → socket`.
- On connect: `SUBSCRIBE user:{userId}` (and optionally `device:{deviceId}`).
- Presence: Redis keys `presence:device:{id}` with TTL + heartbeat refresh.
- Typing: ephemeral Redis keys or short-TTL pub/sub events; never durable.

### Why not sticky sessions alone

Sticky helps cache locality but fails on reconnect storms and multi-device. Redis fan-out is required for correctness.

### Upgrade path

- MVP: Redis pub/sub (fire-and-forget to online nodes) + Postgres cursor for durability.
- Scale: Redis Streams or dedicated NATS subject per shard; consumer groups for push workers.
- Kafka only if multi-region event bus demand appears (Phase 7+).

## Consequences

- Pub/sub message loss is OK **only if** offline sync is correct.
- Nodes must handle slow consumers (per-socket buffers, disconnect on backpressure).
- Cross-region later needs sticky region affinity or dual-publish.

## Alternatives considered

- **Sticky WS only:** incorrect for multi-device / multi-node.
- **NATS from day one:** valid; deferred to keep MVP ops surface small (BullMQ already on Redis). Documented upgrade in Phase 7.

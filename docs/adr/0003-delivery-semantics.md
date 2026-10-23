# ADR 0003 — Delivery semantics

Status: Proposed  
Date: 2026-10-24

## Context

Chat apps need “it arrived” confidence without exactly-once messaging systems.

## Decision

**At-least-once delivery** with **idempotent consumers**.

### Path

1. Client sends over WebSocket (or REST fallback) with `client_message_id`.
2. API validates, persists envelope + allocates `seq`, commits.
3. API acks `{ client_message_id, server_message_id, seq, server_ts }`.
4. Fan-out publishes to Redis (pub/sub or streams) and/or queue for offline/push.
5. Online recipients receive `message.new`; they ack `delivered`.
6. Read receipts are explicit client events (`receipt.read`), respect privacy settings.

### Deduplication

- Persist: unique `(sender_device_id, client_message_id)` → return original ack on retry.
- Recipients: track last applied `seq` per conversation per device; ignore duplicate envelopes.
- Push workers: idempotency key = `server_message_id` + `device_id`.

### Failure modes

- Ack lost after commit → client retries → same ack (idempotent).
- Fan-out lost → offline sync cursor recovers; push as backup wake-up.
- Partial multi-device fan-out → per-device delivery rows; retries until delivered or device revoked.

### Guarantees

- **Message loss target: 0** for accepted (acked) messages under durable Postgres commit.
- Recipients may see duplicates briefly; UI must coalesce by `server_message_id`.

## Consequences

- Delivery state table grows with recipients × messages; partition/archive in Phase 7.
- Exactly-once is not promised across the wire; exactly-once *effects* via idempotency.

## Alternatives considered

- **Exactly-once middleware:** expensive, still breaks at client boundaries.
- **Best-effort only:** incompatible with NFR “message loss = 0” for accepted sends.

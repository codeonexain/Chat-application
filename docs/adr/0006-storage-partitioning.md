# ADR 0006 — Storage partitioning plan

Status: Proposed  
Date: 2026-10-24

## Context

Messages dominate storage growth. At ~1M users, a single hot table becomes painful without a plan.

## Decision

### Phases 0–6

- Single primary Postgres.
- Hot tables: `messages`, `message_delivery`, `conversation_events`.
- Indexes only as needed; no premature sharding.
- Soft retention knobs prepared (columns + jobs) but default retain.

### Phase 7

1. **Partition `messages` by time** (monthly range partitions) on `created_at`, with `conversation_id, seq` uniqueness enforced carefully (seq allocated in conversation row; uniqueness globally via `(conversation_id, seq)`).
2. **Archive cold partitions** to cheaper object storage (encrypted envelopes as blobs) + metadata index retained.
3. **Read replicas** for sync-heavy GETs; writes stay on primary.
4. Optional: shard by `conversation_id` hash only if a single primary cannot meet p95 — decision gate at load-test evidence.

### Object storage

- Media in S3-compatible store, keys namespaced `media/{userId}/{hashOrId}`.
- Lifecycle rules for incomplete multipart uploads and orphan GC (Phase 5).

## Consequences

- App code must not assume full-table scans.
- Migrations that rewrite `messages` need expand/contract.
- Cross-partition transactions avoided; delivery updates stay keyed by message id.

## Alternatives considered

- **Shard by user from day one:** operational cost too high for team size.
- **Cassandra/Scylla for messages:** strong write path, weaker relational joins; revisit only with evidence.

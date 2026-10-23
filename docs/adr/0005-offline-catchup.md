# ADR 0005 — Offline catch-up

Status: Proposed  
Date: 2026-10-24

## Context

Clients disconnect; they must recover without full history download every time.

## Decision

**Cursor-based sync per device.**

- Device stores `cursor` = map of `conversation_id → last_seq` (or a global event log cursor in later optimization).
- On reconnect: `GET /v1/sync?since=<opaque>` or WebSocket `sync.request`.
- Server returns:
  - new/changed conversations (membership metadata)
  - message envelopes with `seq > cursor`
  - receipt and membership events in order
  - pagination with `next_cursor` (max page size enforced)
- Tombstones for deletes-for-everyone and redactions included in the stream.

### Gap handling

If client detects `seq` gap after live events, it issues a range fetch `seq_from..seq_to` for that conversation.

### Push role

Push is a **wake-up**, not the source of truth. Payload contains conversation hint + `server_message_id` at most (E2EE-aware: no plaintext).

## Consequences

- Sync endpoints are hot paths; indexes on `(conversation_id, seq)` are mandatory.
- Large offline gaps need chunked sync and client progress UI.
- “History for new group members” policy is separate (usually no backfill of ciphertext the member cannot decrypt).

## Alternatives considered

- **Full mailbox dump:** simple, does not scale.
- **CRDT merge:** overkill for linear chat.

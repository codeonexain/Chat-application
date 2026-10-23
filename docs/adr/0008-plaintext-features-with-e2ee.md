# ADR 0008 — Plaintext-needing features under E2EE

Status: Proposed  
Date: 2026-10-24

## Context

Live translation, catch-up summaries, server search, voice-note transcripts, and message-to-task need plaintext. E2EE forbids silent server access.

## Decision

Classify every feature:

| Class | Rule | Examples |
|---|---|---|
| A — On-device | Default for E2EE chats | Search, local summaries, client translation |
| B — Opt-in server assist | Explicit consent; separate processing pipeline; plaintext never mixed into E2EE store | Cloud translation, cloud transcripts |
| C — Metadata-only | Always allowed | Delivery state, abuse rate signals, report counts |
| D — Non-E2EE surfaces | Clearly marked chats/bots | Mini-apps public channels (later) |

### Implementation rules

1. No table column named for plaintext body on E2EE messages.
2. Opt-in features write to `server_assist_*` tables with retention TTL and consent audit row.
3. Push, link previews, and thumbnails never require server plaintext of chat bodies (link previews use user-supplied URL with SSRF guards; media thumbs from client or encrypted-object metadata).
4. Abuse reports may include **user-forwarded** evidence ciphertext or client-decrypted attachments the user chooses to submit.

## Consequences

- Product must label “Server processing on” in UI.
- Cost caps for AI features are mandatory (Phase 9).
- Legal export of assist-feature plaintext is scoped to consent window.

## Alternatives considered

- **Break E2EE for convenience:** rejected.
- **Homomorphic / TEE decryption:** out of budget; revisit only with dedicated security review.

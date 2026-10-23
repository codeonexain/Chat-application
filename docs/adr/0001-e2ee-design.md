# ADR 0001 — End-to-end encryption design

Status: Proposed  
Date: 2026-10-24  
Phase ownership: designed now, built in Phase 3 (key material from Phase 1)

## Context

Relay must support WhatsApp-style privacy: the server relays ciphertext and cannot read message bodies. Multi-device and groups complicate key distribution. Some later features (search, translation, summaries) need plaintext unless they run on-device.

## Decision

Adopt the **Signal protocol** family via **libsignal** (or a maintained TypeScript-compatible binding / FFI wrapper):

| Artifact | Who holds it | Server stores? |
|---|---|---|
| Identity key pair | Device | Public identity key only |
| Signed pre-key | Device | Public + signature |
| One-time pre-keys | Device | Public only; depletable |
| Session / ratchet state | Device | Never |
| Sender keys (groups) | Device | Never |
| Message body | Encrypted on device | Ciphertext envelope only |
| Media | Client-encrypted before upload | Encrypted blob + opaque metadata |

### Devices

- Each login creates a **device** with its own identity key and pre-key bundle.
- Sending to a user = encrypt a separate envelope **per recipient device** (1:1) or use **sender keys** after group key distribution (groups).
- Device add/remove triggers key-change notifications to contacts who have sessions.

### Groups

- Membership and roles are server-visible (metadata).
- Content uses Signal **sender keys**: each member distributes a sender key over pairwise sessions; subsequent group messages are one ciphertext to the group.
- New members do **not** receive historical plaintext unless an existing member explicitly shares a history export (client feature); server only has ciphertext history.

### What the server can see

- User IDs, device IDs, conversation IDs, membership, timestamps, approximate sizes, delivery state transitions, push tokens, rate-limit counters.
- Envelope ciphertext and media ciphertext.
- Never: message plaintext, media plaintext, ratchet state, PIN / vault secrets.

### Features that need plaintext

Default: **on-device only**.  
Opt-in server processing (translation, summaries, search index): explicit per-chat or per-account consent, separate non-E2EE or “server-assisted” conversation class, clearly labeled in API and UI. Never silently decrypt E2EE chats.

### Backups

Opt-in encrypted backup: client encrypts with a user-held key (or key derived from a recovery passphrase). Server stores opaque backup blobs. Restore is client-side.

## Consequences

- Server search across E2EE chats is impossible without opt-in.
- Push notifications must be content-hiding (generic title/body) unless the user opts into revealing previews (still client-local preference; server still sends opaque payload).
- Pre-key replenishment is a first-class API; exhaustion is a production incident class.
- Compliance exports of *content* require client cooperation or opt-in plaintext vaults; server export covers account metadata and ciphertext.

## Alternatives considered

- **Server-side encryption only (TLS + at-rest):** simpler, fails privacy goal.
- **Sealed sender / metadata-hiding to MLS:** stronger privacy, higher complexity; revisit after Phase 7.
- **MLS for groups only:** good long-term; Signal sender keys chosen for WhatsApp-parity and ecosystem familiarity in MVP phases.

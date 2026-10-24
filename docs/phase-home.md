# Phase Home — WhatsApp Chats surface

**Status:** Product slice on API `0.9.0` (no new migration; inbox semantics + search/calls list).

Inserted after Phase 5; **Phase 6 Push remains deferred**.

## Server

- **Archive filter:** `GET /v1/conversations?archived=true` returns **archived only** (was incorrectly “include archived”). Default list is active inbox.
- **List enrichment:** `last_message_type`, `last_sender_id`, `last_delivery_state` for preview ticks / media labels.
- **Mark unread:** `POST /v1/conversations/{id}/unread` lowers `last_read_seq` so unread ≥ 1 when possible.
- **Message search:** `GET /v1/search/messages?q=` — plaintext `ILIKE` across memberships (E2EE ciphertext bodies are empty / skipped).
- **Call history:** `GET /v1/calls` — recent `call_sessions` for the user.

## Flutter

- **MainShell** bottom nav: Chats · Updates · Calls.
- **Chats:** filter chips (All / Unread / Groups), archived row, overflow menu, search entry, pin/mute/ticks/typing on tiles.
- **Gestures:** swipe mute↔unmute / archive; long-press multi-select with bulk pin/mute/archive/mark-read/unread/clear.
- **Archived screen** with unarchive swipe.
- **Search screen:** local chat filter + server message hits.
- **Calls tab:** history list → open conversation.

## Notes

- Message search only matches **plaintext** bodies. Encrypted envelopes do not appear in search (documented intentional).
- Communities, Labels, Chat lock, Broadcast lists, and FCM stay out of this phase.

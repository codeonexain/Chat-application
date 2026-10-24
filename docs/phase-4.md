# Phase 4 — Groups

**Status:** Completion slice on API `0.7.0` (migration `014_groups_p4.sql`).

## Server

- Group create, add/remove members, richer `GET …/members` (`{user_id, role}` + legacy `member_ids`).
- `PATCH /v1/conversations/{id}/group` — title, description, `join_approval_required`.
- Roles: `POST …/members/{userId}/role` (`admin`|`member`); `POST …/transfer-owner`.
- Last owner cannot leave or be demoted without transfer.
- Invites: create with `expires_at` / `max_uses` / `requires_approval`; list; revoke.
- Join via `POST /v1/joins`; pending queue approve/reject with system messages.
- Structured system messages (`message_type=system`, JSON `{"kind":…}`) + `conversation_events`.
- WS: `group.member_added`, `group.member_removed`, `group.system` (plus `message.new`).
- Mentions: `mentioned_user_ids` on send; must be current members.

## Flutter

- Chat info: roles, transfer, edit settings, invite create/copy/revoke, join queue.
- Join-by-token screen from home.
- Composer `@` mention picker; system bubbles centered.
- Group E2EE sender keys unchanged from P3 (SKDM on next send after membership change).

## Out of scope

- Full Phase Gate (k6/chaos), group avatars (P5), server-side sender-key store.

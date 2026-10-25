# Relay — Implemented & Integrated Features

**Product:** Relay (WhatsApp-shaped messenger, email identity — no phone)  
**Clients:** Flutter (`app/`) · **API:** Go Chi (`backend/`) **v1.7.0**  
**Migrations:** `001` → `023`  
**Last inventory:** 2026-10-25

This document is the single inventory of what is **built and wired end-to-end** (API + Flutter), what is **API-only / stub**, and what is **intentionally out of scope**.

---

## 1. Stack snapshot

| Layer | Choice |
| --- | --- |
| Mobile / desktop client | Flutter + Provider |
| API | Go 1.22+, Chi, pgx |
| Realtime | WebSocket hub (+ Redis bridge when available) |
| Data | PostgreSQL |
| Optional infra | Redis (presence/pubsub), NATS, MinIO |
| Push | FCM when Firebase configured; else `relay-dev-*` token |
| E2EE | Signal-style keys / envelopes (libsignal client path) |
| Calling | WebRTC (`flutter_webrtc`) + REST/WS signaling |

Shell navigation (WhatsApp-style): **Chats · Updates · Communities · Calls**.

---

## 2. Auth & account

| Feature | Backend | Flutter integration | Where in app |
| --- | --- | --- | --- |
| Email + password signup / signin | ✅ | ✅ | Auth screen |
| Access + refresh tokens | ✅ | ✅ | `SessionStore` / `AuthService` |
| Token refresh | ✅ | ✅ | Bootstrap / 401 path |
| Logout / logout-all devices | ✅ | ✅ | Settings |
| Change password | ✅ | ✅ | Settings → Account |
| Forgot / reset password | ✅ | ✅ | Forgot password screen |
| **Email OTP** signup / signin / verify | ✅ | ✅ | Auth (OTP toggle) — **no phone OTP** |
| Profile (name, about, avatar URL) | ✅ | ✅ | Account / Profile |
| Privacy settings (last seen, photo, groups, receipts) | ✅ | ✅ | Settings → Privacy |
| Quiet hours / notification prefs | ✅ | ✅ | Settings → Notifications |
| Linked devices list + revoke | ✅ | ✅ | Settings → Devices |
| Device link code + redeem | ✅ | ✅ | Devices QR / Auth → Scan QR |
| Camera QR scan for device link | ✅ | ✅ | `LinkDeviceScanScreen` |
| Block / unblock + discover by email | ✅ | ✅ | Settings → Blocked; chat info block |
| Account export (JSON) | ✅ | ✅ | Settings → Storage and data |
| Account delete (password + grace) | ✅ | ✅ | Storage and data |
| **Dual local accounts** (max 2 slots) | — (client) | ✅ | Settings → Accounts |

**Not implemented (by design):** phone/E.164 OTP, usernames, Meta-style cloud multi-account sync, passkeys/2FA.

---

## 3. Chats & messaging

| Feature | Backend | Flutter | Where |
| --- | --- | --- | --- |
| Direct conversations | ✅ | ✅ | New chat |
| Group create / title / description | ✅ | ✅ | New group; chat info |
| Members add/remove / roles / transfer owner | ✅ | ✅ | Chat info |
| Invite links + join + revoke | ✅ | ✅ | Chat info; Join group |
| Join approval + join requests | ✅ | ✅ | Chat info (admins) |
| Message send (text) | ✅ | ✅ | Chat composer |
| Reply / edit / delete for me / delete for everyone | ✅ | ✅ | Long-press |
| Delivery + read receipts (ticks) | ✅ | ✅ | Bubbles |
| Reactions | ✅ | ✅ | Long-press |
| Star / unstar + starred list | ✅ | ✅ | Long-press; Home / Settings |
| Forward | ✅ | ✅ | Long-press |
| Mentions (`@userId`) in groups | ✅ | ✅ | Composer / mention picker |
| Typing indicators (WS) | ✅ | ✅ | Chat header |
| Presence | ✅ | ✅ | Loaded with chat |
| Search messages | ✅ | ✅ | Home search; in-chat search |
| Mute / unmute / pin / archive / clear / mark unread | ✅ | ✅ | Chat menu; home bulk select |
| Disappearing messages timer | ✅ | ✅ | Chat info |
| Polls create + vote | ✅ | ✅ | Chat ⋮ → Create poll |
| Poll voters → **create group** | ✅ | ✅ | Long-press poll → Poll → create group |
| **View-once** open/consume | ✅ | ✅ | Attach → View-once; tap bubble |
| **Album** multi-photo (+ gallery) | ✅ | ✅ | Attach → Album; tap bubble |
| **Scan document** (preview lite) | ✅ | ✅ | Attach → Scan (camera + preview) |
| **Highlights** strip | ✅ | ✅ | Long-press → Highlight; chip strip |
| **Group online count** | ✅ | ✅ | Group chat subtitle |
| **Restricted / advanced chat privacy** | ✅ | ✅ | Chat info → Advanced chat privacy |
| **Theme presets** (keys, not Meta AI) | ✅ | ✅ | Chat info → Chat theme |
| **Sticker maker** (static/animated/avatar) | ✅ | ✅ | Attach → Sticker maker |
| **Transfer package** (JSON + redeem code) | ✅ | ✅ | Settings → Storage and data |
| **Rich missed-call notes** | ✅ | ✅ | Calls → long-press missed |
| Link previews | ✅ | ✅ | Via API when sending URLs |
| Per-chat **clear media** (hide via `message_hides`) | ✅ | ✅ | Chat info |
| **On-device translate** (server pass-through + client dictionary stub) | ✅ stub | ✅ | Long-press → Translate |
| **Scheduled messages** | ✅ (+ 30s flush ticker) | ✅ | Chat ⋮ → Scheduled; Settings → Scheduled |
| **Chat lists** (custom filters) | ✅ | ✅ | Home ⋮ → Lists |

Realtime: WS ticket + `/v1/ws`; sync cursor endpoints; companion sync on session bootstrap (`GET /v1/sync/companion`).

---

## 4. Media, stickers, GIFs

| Feature | Backend | Flutter | Where |
| --- | --- | --- | --- |
| Presigned / local media upload pipeline | ✅ | ✅ | Paperclip / image / file / voice file |
| Attach media to messages | ✅ | ✅ | Composer |
| Download / display | ✅ | ✅ | Bubbles |
| Sticker packs (incl. image stickers) | ✅ | ✅ | Sticker/GIF picker |
| GIF search (Tenor if keyed, else curated) | ✅ | ✅ | Same picker |
| Channel post `media_id` | ✅ | API ready | Channel create post accepts media |

Env: MinIO for object storage; `TENOR_API_KEY` optional.

---

## 5. Groups (advanced)

Covered under chats, plus:

- Role model: owner / admin / member  
- Invite links with optional expiry / max uses / approval  
- Join requests approve / reject  
- E2EE required toggle per conversation  

---

## 6. End-to-end encryption (Signal path)

| Feature | Backend | Flutter | Where |
| --- | --- | --- | --- |
| Device key bundle + prekeys | ✅ | ✅ | Auto on session bootstrap / chat load |
| Peer key bundles for encrypt | ✅ | ✅ | Send path |
| Conversation E2EE required flag | ✅ | ✅ | Chat info switch |
| Safety number ack | ✅ | ✅ | API wired |
| Encrypted key backup upload / restore | ✅ | ✅ | Chat info |

Client: `E2EEClient`, Signal store, sender keys, plaintext cache, self-seal.

---

## 7. Calls & voice

| Feature | Backend | Flutter | Where |
| --- | --- | --- | --- |
| 1:1 voice / video call (WebRTC SDP + ICE) | ✅ | ✅ | Chat ⋮; incoming banner; Active call screen |
| Call log | ✅ | ✅ | Calls tab |
| ICE trickle | ✅ | ✅ | Call session |
| STUN default; optional TURN | ✅ | ✅ | API ICE servers |
| **Group call** start + multi-invite signal | ✅ | ✅ | Chat ⋮ → Group call (groups) |
| **Call links** create / join by token | ✅ | ✅ | Chat ⋮ → Create call link |
| **Voice rooms** start / join / leave / close | ✅ | ✅ | Chat ⋮ → Voice room |
| **Scheduled calls** | ✅ | ✅ | Scheduled screens |

Notes: call links use link-token sessions (self-callee path avoided for normal StartCall validation). Voice rooms are product-lite presence rooms, not LiveKit-scale SFU.

---

## 8. Status & Channels (Updates tab)

| Feature | Backend | Flutter | Where |
| --- | --- | --- | --- |
| Status feed / post / view | ✅ | ✅ | Updates → Status |
| Status music title (+ mention conversation field on API) | ✅ | ✅ music UI | Status composer |
| Status media_id | ✅ | API | Post body |
| Channels discover / create / follow | ✅ | ✅ | Updates → Channels |
| Channel posts (owner broadcast) | ✅ | ✅ | Channel detail |
| Channel post reactions | ✅ | ✅ | React on post |
| WS `channel.post` to followers | ✅ | via realtime | — |

---

## 9. Communities

| Feature | Backend | Flutter | Where |
| --- | --- | --- | --- |
| Create / list / detail | ✅ | ✅ | Communities tab |
| Members | ✅ | ✅ | Community detail |
| Link / unlink group chats | ✅ | ✅ | Community detail |
| **Events** create + list | ✅ | ✅ | Community detail |
| **Event RSVP** (going / maybe / cant) | ✅ | ✅ | Event trailing menu |
| **Announcements** (admin/owner) | ✅ | ✅ | Campaign button |

---

## 10. Push & realtime ops

| Feature | Backend | Flutter | Notes |
| --- | --- | --- | --- |
| Push token register / unregister | ✅ | ✅ | `PushTokenService` + bootstrap |
| FCM when Firebase options present | ✅ scaffold | ✅ | Else `relay-dev-{deviceId}` or pref override |
| WS reconnect backoff + jitter | ✅ | ✅ | Realtime client |
| Rate-limit headers + 429 | ✅ | — | Client sees errors |
| Load-shed while draining | ✅ | — | 503 on ready/WS |
| Soft cap WS connections per user | ✅ | — | Hub gate |
| Companion device sync cursor | ✅ | ✅ | Session bootstrap |

---

## 11. Inbox / home UX

| Feature | Integrated | Where |
| --- | --- | --- |
| Conversation list + unread | ✅ | Chats |
| Filters: All / Unread / Groups | ✅ | Home chips |
| Bulk select: read / mute / archive / pin / clear | ✅ | Home selection mode |
| Archived chats | ✅ | Home ⋮ → Archived |
| Search chats / messages | ✅ | Search |
| FAB: new chat / new group | ✅ | Home FAB |
| Custom **Lists** | ✅ | Home ⋮ → Lists |

---

## 12. Settings hub (map)

```
Settings
├── Account (profile, password)
├── Privacy
├── Notifications
├── Linked devices (+ QR link code)
├── Accounts (dual local slots)
├── Scheduled (messages + calls)
├── Blocked contacts
├── Starred messages
├── Storage and data (export / delete)
└── About
```

---

## 13. API surface (high level)

**Current OpenAPI version:** `1.7.0` (`backend/openapi/openapi.yaml`)

Major route groups:

- `/v1/auth/*` — password, OTP, device-link, logout  
- `/v1/me/*`, `/v1/account`, `/v1/devices`, `/v1/blocks`, `/v1/contacts/discover`  
- `/v1/conversations/*`, `/v1/messages/*`, `/v1/sync`, `/v1/search/messages`  
- `/v1/media/*`, `/v1/link-previews`, `/v1/push/tokens`  
- `/v1/devices/me/keys`, key-bundles, `/v1/backups`, `/v1/safety-numbers/ack`  
- `/v1/status`, `/v1/calls`, `/v1/calls/group`, `/v1/calls/link*`  
- `/v1/communities/*` (+ events, announcements)  
- `/v1/channels/*` (+ post reactions)  
- `/v1/stickers/*`, `/v1/stickers/maker`, `/v1/gifs/search`  
- `/v1/lists`, `/v1/scheduled/*`, `/v1/voice-rooms/*`  
- `/v1/sync/companion`, `/v1/translate`, `/v1/conversations/{id}/clear-media`  
- `/v1/theme-presets`, `/v1/transfer/*`, privacy / highlights / online / view-once / poll create-group  
- `/v1/ws`, `/healthz`, `/readyz`, `/v1/meta`, `/openapi.yaml`, `/docs`

---

## 14. Migration timeline (feature-bearing)

| Migration | Theme |
| --- | --- |
| 001–002 | Init, auth |
| 003–006 | Messaging, hides, chat UX, inbox controls |
| 007–008 | Groups, media |
| 009–011 | Push, E2EE, status/calls |
| 012–013 | Parity hardening, E2EE P3 |
| 014–016 | Groups P4, media P5, push P6 |
| 017 | Settings / auth extras |
| 018 | Gap parity (communities, stickers, device link, …) |
| 019 | Email OTP + channels |
| 020 | Complete gaps (QR/camera, sticker images, …) |
| **021** | **High-impact** (lists, schedule, events, voice rooms, group/link calls, reactions, sync cursors, …) |
| **022** | **Medium-impact** (edit history, message info, themes, broadcast, location/contact/album, chat events, storage, export, missed-call notes, stickers) |
| **023** | **Polish** (restricted privacy, theme presets, transfer packages, highlights, view-once opens, sticker maker, rich missed notes) |

Apply through `023_polish_pack.sql` and restart the API for full **1.7.0** behavior. See `docs/phase-polish.md`.

---

## 15. Intentionally omitted / stubbed

| Item | Status |
| --- | --- |
| Phone OTP / SMS identity | **Omitted** (email only) |
| Usernames / @handles as identity | **Omitted** |
| Meta Pay / payments | Not built |
| Full LiveKit / SFU voice rooms | Product-lite rooms only |
| Production-grade ML translate | Dictionary stub + server pass-through |
| Full multi-device history sync (WhatsApp MD) | Companion cursor slice only |
| Store-ready Firebase without configure | Scaffold + dart-defines; needs `flutterfire configure` |
| Full P7 chaos / k6 / k8s gate | Soft limits only |
| TURN-required NATs without env TURN | Optional `TURN_*` env |

---

## 16. How to verify locally

1. Migrate DB through `023`.  
2. Run API (`backend/cmd/api`) — check `GET /v1/meta` → `version: 1.7.0`.  
3. Run Flutter `app/` against API base URL in `core/config.dart`.  
4. Smoke: sign in (password or email OTP) → chat → call → Updates (status/channels) → Communities (event/announce) → Settings (accounts, scheduled, devices, transfer).

Phase write-ups (incremental): `docs/phase-*.md`, especially `phase-polish.md`, `phase-medium-impact.md`, `phase-high-impact.md`.

---

## 17. Integration matrix (quick)

| Area | API | Flutter UI | Realtime / background |
| --- | --- | --- | --- |
| Auth + OTP + settings | ✅ | ✅ | — |
| Messaging + inbox | ✅ | ✅ | WS |
| Groups + invites | ✅ | ✅ | — |
| Media / stickers / GIF | ✅ | ✅ | — |
| E2EE + backup | ✅ | ✅ | Bootstrap |
| Status + channels | ✅ | ✅ | WS channel posts |
| Communities + events | ✅ | ✅ | WS announcements |
| 1:1 + group calls + links | ✅ | ✅ | WS call.* |
| Voice rooms | ✅ | ✅ | WS open event |
| Lists + schedule | ✅ | ✅ | API flush ticker |
| Push | ✅ | ✅ | Bootstrap |
| Dual accounts | — | ✅ | Local slots |
| Translate / clear media | ✅ | ✅ | — |
| Companion sync | ✅ | ✅ | Bootstrap |

**Bottom line:** Relay is a WhatsApp-shaped email-identity messenger with chats, groups, media, E2EE path, WebRTC calling, status/channels, communities, high/medium impact extras, and **1.7 polish** (view-once/albums/scanner, sticker maker, rich missed notes, theme presets, JSON transfer, restricted chat, group online/highlights/poll→group) — wired, not WA-grade UX.

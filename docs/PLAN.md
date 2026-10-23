# Relay — Backend Implementation Plan

**Status:** Approved with amendments — Phase 0 in progress  
**Date:** 2026-10-24  
**Approved decisions:**
- **Keep Go** (not Node/TS). Stack: Go 1.22+, Chi, gorilla/websocket, pgx, Redis, NATS JetStream (queue), MinIO/S3, Docker, GitHub Actions, OpenTelemetry-ready slog, Sentry later.
- **Auth: email + password** first (phone OTP deferred / optional later).
- Monorepo: `app/` Flutter, `backend/` Go.

**Stack:** Go + Chi + `ws` + PostgreSQL (pgx + SQL migrations) + Redis + NATS JetStream + S3-compatible (MinIO local) + FCM/APNs later + libsignal later + Docker + GitHub Actions + slog/OTel + tests with `testing` + Testcontainers + httptest.

## Product context

| Field | Value |
|---|---|
| App | **Relay** |
| Positioning | Mobile-first messenger; English-first, i18n-ready |
| Clients | iOS, Android, web |
| Scale target | **1M MAU** design headroom |
| Team | **2–4** engineers |
| Budget | **Medium** |
| Cloud | **AWS** (S3, ECS/Fargate or EKS later) |
| Auth | **Email + password** (Phase 1); phone OTP optional later |

---

## 1. Architecture overview

### 1.1 Component diagram

```mermaid
flowchart TB
  subgraph clients [Clients]
    iOS[iOS]
    Android[Android]
    Web[Web]
  end

  subgraph edge [Edge]
    LB[Load Balancer / TLS]
  end

  subgraph app_tier [Stateless app tier]
    API[Fastify REST]
    WS[WebSocket nodes]
    Worker[BullMQ workers]
  end

  subgraph data [Stateful data plane]
    PG[(PostgreSQL primary)]
    PGR[(Postgres read replica Phase 7)]
    Redis[(Redis: presence pubsub ratelimit queues)]
    S3[(S3 / MinIO objects)]
  end

  subgraph external [External]
    SMS[SMS provider]
    FCM[FCM]
    APNs[APNs]
    LiveKit[LiveKit Phase later]
    OTel[OpenTelemetry / Sentry]
  end

  iOS --> LB
  Android --> LB
  Web --> LB
  LB --> API
  LB --> WS
  API --> PG
  API --> Redis
  API --> S3
  WS --> Redis
  WS --> PG
  Worker --> Redis
  Worker --> PG
  Worker --> S3
  Worker --> FCM
  Worker --> APNs
  API --> SMS
  API --> OTel
  WS --> OTel
  Worker --> OTel
  PG -.-> PGR
```

### 1.2 Stateless vs stateful

| Stateless (horizontally scalable) | Stateful |
|---|---|
| Fastify REST processes | PostgreSQL (source of truth) |
| WebSocket gateway processes (local socket maps only) | Redis (presence, pub/sub, rate limits, BullMQ) |
| BullMQ workers | Object storage (media ciphertext) |
| | Device key *public* material in Postgres |

### 1.3 Data flow — “send a message” (E2EE, 1:1)

```mermaid
sequenceDiagram
  autonumber
  participant S as Sender device
  participant WS as WS node
  participant API as Persist path
  participant PG as Postgres
  participant R as Redis
  participant W as Worker
  participant Rd as Recipient devices

  S->>S: Encrypt per recipient device (Signal)
  S->>WS: message.send {client_message_id, envelopes[]}
  WS->>API: validate + authz + idempotency
  API->>PG: INSERT message + delivery rows + seq (txn)
  PG-->>API: server_message_id, seq
  API-->>WS: ack
  WS-->>S: message.ack
  API->>R: PUBLISH user:{recipientId}
  R-->>Rd: message.new (if online on any node)
  API->>R: enqueue push job if no active presence
  W->>Rd: FCM/APNs wake-up (no plaintext)
  Rd->>WS: receipt.delivered
  WS->>PG: update delivery state
  Rd->>WS: receipt.read (if enabled)
```

Offline recipients catch up via cursor sync ([ADR 0005](./adr/0005-offline-catchup.md)).

### 1.4 Key ADRs

| ADR | Topic |
|---|---|
| [0001](./adr/0001-e2ee-design.md) | E2EE, devices, groups, server visibility |
| [0002](./adr/0002-message-ids-and-ordering.md) | IDs + `seq` ordering |
| [0003](./adr/0003-delivery-semantics.md) | At-least-once + idempotent dedupe |
| [0004](./adr/0004-realtime-fanout.md) | Multi-server fan-out |
| [0005](./adr/0005-offline-catchup.md) | Offline sync |
| [0006](./adr/0006-storage-partitioning.md) | Partition / archive plan |
| [0007](./adr/0007-multi-device-model.md) | Multi-device sessions |
| [0008](./adr/0008-plaintext-features-with-e2ee.md) | Search / AI vs E2EE |

---

## 2. Data model (all phases)

Convention: UUIDs unless noted; timestamps `timestamptz`; soft deletes where retention needs tombstones.

### 2.1 Phase map for tables

| Table | Introduced | Extended in |
|---|---|---|
| users | P1 | P8 |
| user_profiles | P1 | |
| privacy_settings | P1 | |
| devices | P1 | P3, P6 |
| otp_challenges | P1 | |
| refresh_tokens | P1 | |
| blocks | P1 | P2, P4, P8 |
| account_erasure_jobs | P1 | P8 |
| contacts / contact discovery | P2 | |
| conversations | P2 | P4, P7 |
| conversation_members | P2 | P4 |
| messages | P2 | P3, P5, P7, P9 |
| message_delivery | P2 | P4, P6, P7 |
| conversation_events | P2 | P4, P7 |
| reactions | P2 | |
| device_key_bundles | P3 | |
| one_time_prekeys | P3 | |
| safety_number_acks | P3 | |
| group_invite_links | P4 | |
| group_join_requests | P4 | |
| media_objects | P5 | |
| push_tokens | P6 | |
| push_delivery_log | P6 | |
| mute_settings | P6 | |
| abuse_reports | P8 | |
| audit_logs | P8 | |
| disappearing_policies | P9 | |
| scheduled_messages | P9 | |
| topic_threads | P9 | |
| identities | P9 | |
| vault_meta | P9 | |
| server_assist_jobs | P9 | |
| bot_installations | P9 | |

### 2.2 Core schema (logical)

**users**  
`id`, `phone_e164` UNIQUE, `email` NULL UNIQUE, `status` (`active|banned|pending_deletion|deleted`), `locale`, `timezone`, `created_at`, `deleted_at`, `deletion_grace_until`

**user_profiles**  
`user_id` PK/FK, `display_name`, `about`, `avatar_media_id` NULL, `updated_at`

**privacy_settings**  
`user_id`, `last_seen_visibility`, `read_receipts_enabled`, `profile_photo_visibility`, `add_permission`

**devices**  
`id`, `user_id`, `platform`, `device_name`, `app_version`, `status`, `last_seen_at`, `created_at`, `revoked_at`  
Index: `(user_id) WHERE status = 'active'`

**otp_challenges**  
`id`, `phone_e164`, `code_hash`, `attempts`, `expires_at`, `consumed_at`, `ip`, `created_at`  
Indexes for rate-limit queries by phone + IP + time.

**refresh_tokens**  
`id`, `user_id`, `device_id`, `family_id`, `token_hash`, `expires_at`, `revoked_at`, `replaced_by`, `created_at`  
Reuse detection: present a revoked-but-replaced token → revoke entire `family_id`.

**blocks**  
`blocker_id`, `blocked_id`, `created_at` PK `(blocker_id, blocked_id)`

**contacts** (server-side matches only)  
`user_id`, `contact_user_id`, `created_at`  
**contact_lookup_nonces** / hashed upload batches with rate limits (no raw phone book storage).

**conversations**  
`id`, `type` (`direct|group`), `title` NULL, `icon_media_id` NULL, `next_seq` BIGINT, `created_by`, `created_at`, `settings` JSONB  
Direct chats: unique pair key `(least_user_id, greatest_user_id)` enforced via `direct_pairs` or deterministic id.

**conversation_members**  
`conversation_id`, `user_id`, `role` (`owner|admin|member`), `joined_at`, `left_at` NULL, `mute_until` NULL, `history_visibility`  
PK `(conversation_id, user_id)`

**messages**  
`id` (server UUID v7), `conversation_id`, `sender_id`, `sender_device_id`, `client_message_id`, `seq` BIGINT, `type` (`text|media|system|reaction_target|…`), `envelope` BYTEA/JSONB (ciphertext + device routing metadata), `reply_to_id` NULL, `edited_at` NULL, `deleted_for_everyone_at` NULL, `expires_at` NULL, `created_at`  
UNIQUE `(conversation_id, seq)`  
UNIQUE `(sender_device_id, client_message_id)`  
INDEX `(conversation_id, seq)`

**message_delivery**  
`message_id`, `recipient_user_id`, `recipient_device_id` NULL (user-level + optional device-level), `state` (`pending|sent|delivered|read`), `updated_at`  
UNIQUE appropriate to chosen grain (start: per user; refine per device in P3).

**conversation_events**  
`id`, `conversation_id`, `seq`, `kind`, `payload` JSONB (membership, key change markers, system), `created_at`

**reactions**  
`message_id`, `user_id`, `emoji`, `created_at` PK `(message_id, user_id, emoji)` or single-emoji-per-user

**device_key_bundles** (P3)  
`device_id` PK, `identity_key`, `signed_prekey_id`, `signed_prekey`, `signed_prekey_sig`, `registration_id`, `updated_at`

**one_time_prekeys** (P3)  
`device_id`, `key_id`, `public_key`, `consumed_at` NULL  
UNIQUE `(device_id, key_id)`

**group_invite_links** (P4)  
`id`, `conversation_id`, `token_hash`, `created_by`, `expires_at`, `revoked_at`, `max_uses`, `use_count`, `requires_approval`

**media_objects** (P5)  
`id`, `owner_user_id`, `storage_key`, `content_type`, `byte_size`, `sha256`, `encryption` metadata (no plaintext key server-side for E2EE), `status` (`pending|uploaded|attached|orphaned|deleted`), `created_at`

**push_tokens** (P6)  
`device_id`, `provider` (`fcm|apns`), `token`, `updated_at`

**abuse_reports / audit_logs / erasure_jobs** (P8) — staff RBAC, evidence refs, job state machine.

**P9 tables** — feature-specific; each sub-phase adds migrations with retention TTLs.

### 2.3 Retention (defaults; confirm in questions)

- Messages: retain until user delete / account erasure (ciphertext).
- Delivery rows: archive after 90 days to cold storage (P7).
- OTP rows: 24h.
- Push logs: 30 days.
- Orphan media GC: 7 days after `pending` without attach.
- Account deletion grace: 30 days (configurable).

---

## 3. API and WebSocket contract

**Base:** `/v1` · Auth: `Authorization: Bearer <access>` · Errors:

```json
{ "error": { "code": "RATE_LIMITED", "message": "...", "request_id": "...", "details": {} } }
```

Artifacts to generate in Phase 0/1: `packages/contracts/openapi.yaml`, `packages/contracts/events.schema.json` (or Zod → OpenAPI).

### 3.1 REST (summary; full OpenAPI in Phase 0/1)

| Method | Path | Phase | Auth | Rate limit class |
|---|---|---|---|---|
| GET | `/healthz` | 0 | no | none |
| GET | `/readyz` | 0 | no | none |
| POST | `/v1/auth/otp/request` | 1 | no | phone+IP strict |
| POST | `/v1/auth/otp/verify` | 1 | no | phone+IP strict |
| POST | `/v1/auth/token/refresh` | 1 | refresh | device |
| POST | `/v1/auth/logout` | 1 | yes | user |
| POST | `/v1/auth/logout-all` | 1 | yes | user |
| DELETE | `/v1/account` | 1 | yes | user |
| GET/PATCH | `/v1/me/profile` | 1 | yes | user |
| GET/PATCH | `/v1/me/privacy` | 1 | yes | user |
| POST | `/v1/blocks` / DELETE `/v1/blocks/{userId}` | 1 | yes | user |
| GET | `/v1/devices` / DELETE `/v1/devices/{id}` | 1 | yes | user |
| PUT | `/v1/devices/{id}/keys` | 3 | yes | device |
| POST | `/v1/devices/{id}/prekeys` | 3 | yes | device |
| GET | `/v1/users/{id}/key-bundle` | 3 | yes | user |
| POST | `/v1/contacts/discover` | 2 | yes | strict |
| GET | `/v1/conversations` | 2 | yes | user |
| POST | `/v1/conversations/direct` | 2 | yes | user |
| GET | `/v1/conversations/{id}/messages` | 2 | yes | user |
| POST | `/v1/conversations/{id}/messages` | 2 | yes | user (REST fallback) |
| GET | `/v1/sync` | 2 | yes | device |
| POST | `/v1/groups` … members, invites | 4 | yes | user |
| POST | `/v1/media/upload-url` | 5 | yes | user |
| POST | `/v1/media/{id}/complete` | 5 | yes | user |
| POST | `/v1/push/tokens` | 6 | yes | device |
| POST | `/v1/reports` | 8 | yes | user |
| GET | `/v1/account/export` | 8 | yes | user |
| … | P9 feature routes | 9 | yes | feature-specific |

### 3.2 WebSocket

**URL:** `/v1/ws?ticket=<short-lived>` (ticket from REST; avoid long-lived tokens in query logs).

**Client → server events**

| Event | Phase | Notes |
|---|---|---|
| `message.send` | 2 | envelopes, `client_message_id`, reply/reaction fields |
| `message.edit` / `message.delete` | 2 | window window for delete-for-everyone |
| `receipt.delivered` / `receipt.read` | 2 | respect privacy |
| `typing.start` / `typing.stop` | 2 | throttled |
| `presence.ping` | 2 | heartbeat |
| `sync.request` | 2 | cursor |
| `keys.prekeys.low` | 3 | replenishment nudge ack |

**Server → client events**

| Event | Phase |
|---|---|
| `message.ack` | 2 |
| `message.new` / `message.edited` / `message.deleted` | 2 |
| `receipt.update` | 2 |
| `typing` / `presence` | 2 |
| `sync.batch` / `sync.gap` | 2 |
| `device.key_change` | 3 |
| `group.member_*` / `group.system` | 4 |
| `push.badge` | 6 |
| `account.suspended` | 8 |

**Auth & limits:** ticket TTL ≤ 2 min; heartbeat 30s; idle close 90s; max frame size; per-connection send rate; backpressure disconnect.

---

## 4. Non-functional targets

| Metric | Target |
|---|---|
| p95 send ack latency (online path, same region) | **≤ 150 ms** |
| p95 WS event fan-out to online device | **≤ 250 ms** |
| Delivery success (accepted → eventually on device or durable mailbox) | **≥ 99.99%** |
| Message loss for acked sends | **0** |
| Availability (API monthly) | **99.9%** MVP → **99.95%** post P7 |
| Max text payload (pre-encryption client limit / envelope size) | **64 KiB** envelope |
| Max media | **64 MiB** (configurable); voice note **16 MiB** |
| Max group size | **512** MVP → **1024** with batching (P4/P7) |
| Rate limits (starting points) | OTP: 5/hour/phone, 20/hour/IP; send: 30/min/user burst 10; discover: 3/day/user |
| Retention | see §2.3 |
| Cost budget (ballpark) | **≤ $40 / 1k MAU / month** infra at target mix (revisit with cloud choice) |

---

## 5. Risk register (top 10)

| # | Risk | Impact | Mitigation |
|---|---|---|---|
| 1 | E2EE implementation bugs / plaintext leaks in logs | Critical | ADR 0001/0008; log redaction; security review P3; never log envelopes decoded |
| 2 | Pre-key exhaustion → silent send failures | High | Replenishment API + alerts on low watermark |
| 3 | Fan-out loss on Redis pub/sub | High | Durable Postgres + sync cursor is source of truth |
| 4 | Refresh token theft / reuse | High | Family revocation; device binding; short access TTL |
| 5 | SMS cost & OTP abuse | High | Provider interface + strict limits + CAPTCHA hook |
| 6 | Hot group conversations | High | Batched fan-out, push collapse, P7 partitioning |
| 7 | Migration locks on `messages` | High | Expand/contract; partitioned alters in P7 |
| 8 | Push/WS race (notify before sync) | Medium | Clients treat push as wake-up; sync reconciles |
| 9 | Multi-region later / split brain | Medium | Single-region until P7 evidence; document affinity |
| 10 | Scope creep from P9 into core | Medium | Hard phase gates; feature flags |

---

## 6. Phase list

Effort estimates assume **one senior-equivalent engineer-day = 1 d**. Adjust for team size.

---

### Phase 0 — Foundations  
**Goal:** Production-grade skeleton that fails closed and is CI-proven.  
**In:** repo layout, TS strict, lint/format, env validation, logging, errors, health/ready, graceful shutdown, Docker compose (Postgres, Redis, MinIO), migrations, seeds, CI, Testcontainers helpers, security headers, CORS allow-list, body limits, rate-limit framework, OpenAPI generation, `.cursor/rules/`.  
**Out:** auth, chat, E2EE.  
**Deliverables:** runnable API returning health; compose stack; green CI; `docs/phase-0.md`.  
**Edge cases:** bad env; DB/Redis down at boot and mid-run; SIGTERM under load; clock skew notes; unhandled rejections → process fail.  
**Tests:** boot/config; readiness fail when deps down; graceful shutdown; rate-limit middleware unit; OpenAPI smoke.  
**Observability:** request_id logs, basic RED metrics, Sentry hook (DSN optional).  
**DoD:** Phase Gate §7.  
**Estimate:** **8–12 d**

---

### Phase 1 — Identity, auth, devices  
**Goal:** Phone OTP (+ optional email), sessions, devices, profile, privacy, blocks, deletion grace.  
**In:** OTP provider interface + fake; access/refresh; device registration; logout/logout-all; profile; privacy; blocks; deletion job stub scheduled.  
**Out:** messaging, E2EE key exchange (store device row only; key bundle endpoints stubbed closed until P3 **or** minimal placeholder tables — prefer closed).  
**Edge cases:** OTP brute force/enumeration; resend abuse; expired/replayed codes; number recycling; concurrent login; refresh race; stolen refresh reuse; banned user with valid token; unicode names; oversize photos; SIM swap notes; rate limits.  
**Tests:** Testcontainers auth flows; refresh reuse; concurrency on refresh; enumeration-resistant responses.  
**Observability:** auth success/fail metrics; OTP provider latency.  
**Estimate:** **14–20 d**

---

### Phase 2 — Contacts and 1:1 messaging core  
**Goal:** Discover contacts; 1:1 ciphertext-ready envelopes (may still be opaque blobs before full Signal); WS send/ack; delivery states; sync; edit/delete; reply/reactions; typing/presence.  
**In:** as brief.  
**Out:** groups, full Signal, media upload, push.  
**Edge cases:** idempotent retries; out-of-order acks; blocked/deleted recipients; empty/huge messages; unicode; WS drop mid-send; multi-device; restart mid-fan-out; clock skew; replay after reconnect; backpressure; read receipts off; history gaps; phone number change.  
**Tests:** concurrency send same `client_message_id`; sync gap fill; block enforcement; WS reconnect suite.  
**Observability:** send ack latency histogram; WS connections; fan-out failures.  
**Estimate:** **20–28 d**

---

### Phase 3 — End-to-end encryption  
**Goal:** libsignal key exchange, envelopes, per-device fan-out, safety numbers, key change events, encrypted backup design doc + APIs for blob store.  
**Edge cases:** pre-key exhaustion; replay; device add/remove mid-chat; reinstall; out-of-order ratchet; no plaintext logs; malformed ciphertext; version/downgrade.  
**Tests:** key bundle lifecycle; exhaustion; multi-device encrypt routing; negative tests that plaintext never persisted.  
**Estimate:** **18–25 d**

---

### Phase 4 — Groups  
**Goal:** Group lifecycle, roles, invites, join approval, sender keys, system messages, mentions.  
**Edge cases:** concurrent admin actions; last admin; owner transfer; removed user still connected; duplicate adds; large group batching; invite abuse; blocked users; rename races; membership vs message ordering.  
**Estimate:** **16–22 d**

---

### Phase 5 — Media and files  
**Goal:** Signed upload/download, client-side media encryption, workers for quarantine/GC, voice notes, link previews with SSRF protection.  
**Edge cases:** abort/resume; content-type spoof; zip bombs; upload-never-send; expired URLs; hash dedupe; storage outage; quota; EXIF strip (client responsibility documented); delete-for-everyone object GC.  
**Estimate:** **14–20 d**

---

### Phase 6 — Push and delivery reliability  
**Goal:** FCM/APNs, collapse keys, mute/quiet hours, retries, DLQ, token cleanup; E2EE-aware payloads.  
**Edge cases:** stale tokens; provider outage; duplicate pushes; push before WS; storms; logged-out device; TZ quiet hours; provider rate limits.  
**Estimate:** **10–14 d**

---

### Phase 7 — Scale and reliability hardening  
**Goal:** Multi-node WS proof, presence at scale, partitioning/archival, replicas, load shedding, abuse controls, chaos + k6, ZDD migrations, backups/restore, runbooks.  
**Edge cases:** reconnect herd; Redis failover; hot convos; slow consumers; poison messages; backlog; partial outage; DB failover mid-write; cost caps.  
**Estimate:** **20–30 d**

---

### Phase 8 — Safety, privacy, compliance  
**Goal:** Report/block hardening, suspension, export/erasure that runs, retention, staff RBAC audit, legal process notes.  
**Edge cases:** erase in-flight; deleted user placeholders; export size; staff abuse; backups vs erasure; age gates.  
**Estimate:** **12–18 d**

---

### Phase 9 — Differentiating features (sub-phases)

| Sub | Feature | Est. |
|---|---|---|
| 9a | Disappearing + view-once | 8–12 d |
| 9b | Scheduled / send-later | 6–10 d |
| 9c | Topic threads in groups | 10–14 d |
| 9d | Multiple identities | 10–14 d |
| 9e | Vault chats + decoy PIN (backend support) | 8–12 d |
| 9f | Message-to-task / reminders | 6–10 d |
| 9g | Voice-note transcripts / summaries | 8–12 d |
| 9h | Live translation | 8–12 d |
| 9i | Catch-up summaries (on-device / opt-in) | 8–12 d |
| 9j | Mini-apps / bots platform | 20–30 d |

Each sub-phase has its own Phase Gate and `docs/phase-9x.md`.

---

## 7. Phase Gate (every phase)

A phase is **done** only with evidence for all of:

1. Complete in-scope implementation (no stubs for in-scope work).  
2. Migrations forward + rollback-safe notes; tested empty + from prior data.  
3. Named tests for each listed edge case + universal hostile-input list.  
4. Real Postgres/Redis integration tests; contract tests; concurrency; failure injection; one mutation proof.  
5. Security review: authz, validation, rate limits, no secrets/PII in logs, audit clean at high severity.  
6. Observability: logs, metrics, traces, alerts-as-code, runbook entries.  
7. Small load test vs NFR targets for hot paths.  
8. Docs: OpenAPI regenerated, ADRs updated, `docs/phase-N.md`, rollback plan.  
9. CI green; small PRs.  
10. Hostile self-review (10 bugs/abuse paths) with fixes.

Then **Phase Report** and **STOP** until “start phase N+1”.

---

## 8. Repo layout (planned at Phase 0)

```
/
  apps/api/                 # Fastify + WS entry
  apps/worker/              # BullMQ processors
  packages/contracts/       # OpenAPI + event schemas + TS types
  packages/domain/          # pure domain helpers
  packages/testkit/         # Testcontainers, fakes
  docs/                     # PLAN, ADRs, phase reports, runbooks
  .cursor/rules/            # DoD, test quality, security checklist
  docker-compose.yml
  .github/workflows/ci.yml
```

Disposition of current `app/` (Flutter) and `backend/` (Go) — see questions.

---

## 9. Build rules (locked)

- No application code until this plan is approved.  
- Server never stores/logs E2EE plaintext.  
- Idempotent writes; timeouts + bounded retries on all external calls; paginated lists with max page size.  
- Never weaken tests; never call real SMS/push/storage from tests.  
- Ambiguity on security/retention → ask, don’t guess.

---

## 10. Approval checkpoint

**Step 1 complete:** `docs/PLAN.md` + ADR drafts `docs/adr/0001`–`0008`.

**No Phase 0 code will be written until you approve** (with answers to the questions below, or explicit “approve as-is”).

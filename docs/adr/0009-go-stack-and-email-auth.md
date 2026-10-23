# ADR 0009 — Go stack and email/password auth

Status: Accepted  
Date: 2026-10-24

## Context

The original Cursor brief specified Node.js 22 + TypeScript + phone OTP. This repo already has a Go backend scaffold and a Flutter client using email/password locally.

## Decision

1. **Backend language: Go** (Chi HTTP, gorilla/websocket, pgx, go-redis, NATS JetStream, MinIO/S3 SDK).
2. **Queue:** NATS JetStream from the start (instead of BullMQ); Redis remains for presence, pub/sub fan-out, and rate limits.
3. **Auth (Phase 1):** email + password with hashed secrets, refresh-token families, device registration. Phone OTP is a later optional add-on behind an `OTPProvider` interface.
4. **Tests:** Go `testing`, Testcontainers for Postgres/Redis, `net/http/httptest` for handlers.

## Consequences

- PLAN.md Node/Vitest references are superseded by this ADR.
- Phase 1 edge cases shift from OTP brute-force to password policy, credential stuffing, and email enumeration resistance.
- Existing Flutter `app/` local auth can be pointed at the Go API in Phase 1.

## Alternatives considered

- Rewrite in Node per brief: rejected — keep Go.
- Phone OTP first: rejected for current product direction.

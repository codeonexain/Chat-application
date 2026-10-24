# Phase 5 — Media and files

**Status:** Completion slice on API `0.8.0` (migration `015_media_p5.sql`).

## Server

- **Signed URLs:** MinIO `PresignPut` / `PresignGet` (15m TTL). Memory/tests fall back to auth-proxy `/v1/media/{id}/upload|download`.
- **Validation:** MIME allowlist + magic sniff; 64 MiB general / 16 MiB audio|voice; per-user 5 GiB quota (`users.media_bytes_used`).
- **sha256** on complete/upload; owner-scoped dedupe reuses `storage_key`.
- **DFE GC:** delete-for-everyone orphans media when unreferenced; worker purges `orphaned` + stale pending/unattached.
- **Link previews:** `POST /v1/link-previews` with SSRF guards (block loopback/private/link-local/metadata IPs, redirect checks, 5s / 512 KiB). Cached in `link_previews`.

## Flutter

- Presigned uploads omit Bearer when host differs from API.
- Group media uses `encryptForGroup` (same as text).
- Voice: in-app `record` (AAC) + `just_audio` playback in bubbles; 16 MiB client cap.
- Plaintext URL sends fetch link preview card (skipped when E2EE envelope present).
- Deleted-for-everyone skips media hydrate.

## Client responsibility

- **EXIF / metadata strip** before encrypt+upload is the client’s job (not performed server-side this phase). Prefer stripping on device for photos when shipping production builds.

## Out of scope

- Multipart resume, AV quarantine scanner, server image re-encode, MinIO lifecycle infra, full Phase Gate load tests.

# Phase — UX polish pack (API 1.7)

Wired product slices — not WhatsApp-grade UX. Identity / Meta AI / Business stay out.

## Migration

`023_polish_pack.sql` (+ down):

- `conversation_privacy` — restricted chat flags
- `theme_presets` catalog + richer `conversation_themes` columns
- `transfer_packages` — SHA-256 redeem codes + JSON payload
- `conversation_highlights`
- `view_once_opens`
- `sticker_maker_items`
- missed-call note `duration_ms` / `transcript`

## API (1.7.0)

| Route | Purpose |
| --- | --- |
| `GET/PUT /v1/conversations/{id}/privacy` | Restricted / export / linked / AI flags |
| `GET /v1/theme-presets` | Preset keys (dusk, ocean, …) |
| `POST /v1/conversations/{id}/theme/preset` | Apply preset |
| `POST /v1/transfer/create` · `POST /v1/transfer/redeem` | JSON package + code (not phone move) |
| `GET/POST/DELETE …/highlights` | Highlight strip |
| `GET /v1/conversations/{id}/online` | Group online count |
| `POST /v1/messages/{id}/view-once/open` | Consume view-once for viewer |
| `GET/POST /v1/stickers/maker` | Static / animated / avatar maker (lite) |
| `GET …/poll/voters` · `POST …/poll/create-group` | Voters → create group |
| `POST /v1/calls/{id}/missed-note/rich` | Duration + transcript metadata |

## Flutter

- View-once viewer + album gallery + scan preview dialog
- Sticker maker screen; richer theme presets from catalog
- Missed-call rich note dialog (Calls long-press)
- Transfer create/redeem in Storage and data
- Restricted chat privacy in chat info; translate gated when AI disabled
- Group online subtitle, highlights chip strip, poll → create group

## Verify

1. Apply migration `023`.
2. `go build ./cmd/api` — `GET /v1/meta` → `1.7.0`.
3. Flutter: chat attach menu → view-once / album / scan / sticker maker; chat info → theme + privacy; Settings → transfer; Calls long-press on missed.

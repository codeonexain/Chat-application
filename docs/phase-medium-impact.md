# Medium-impact parity — API 1.6.0 / migration 022

Identity (phone/usernames) and Meta AI / Business / payments intentionally omitted.

## Shipped

| Slice | API | Flutter |
| --- | --- | --- |
| Edit window + history | `PATCH /v1/messages/{id}` (15m) + `/edits` | Edit; Message info shows history |
| Message info (who read) | `GET /v1/messages/{id}/info` | Long-press → Message info |
| View-once photo | existing `view_once` + UI | Attach → View-once photo |
| Album + shared caption | `POST …/album` | Attach → Album |
| Document scan lite | camera → `document` type | Attach → Scan document |
| Location / live location | `POST …/location` | Attach → Location |
| Contact cards | `POST …/contact` | Attach → Contact card |
| Chat themes / wallpapers | `GET/PUT …/theme` | Chat info → Chat theme |
| Broadcast lists | `/v1/broadcasts*` | Home ⋮ → Broadcast lists |
| Chat/group events + RSVP | `/v1/conversations/{id}/events*` | Chat info → Chat events |
| Per-chat storage stats | `GET …/storage` | Chat info → Storage used |
| Chat export (transfer lite) | `POST …/export` | Chat info → Export chat |
| Missed-call notes | `/v1/calls/{id}/missed-note*` | Calls long-press on missed |
| Call link join notify | `…/join-notify` | API (+ WS `call.link_join`) |
| Emoji → sticker suggest | `GET /v1/stickers/suggest` | API ready |
| Custom stickers (maker lite) | `/v1/stickers/mine` | API ready |

## Not in this slice

- Meta AI writing help / summaries / AI backgrounds  
- Business catalogs, ads, channel subscriptions  
- Full iOS↔Android device transfer (export JSON only)  
- Username discovery  

## Migrate

Apply `022_medium_impact.sql`, restart API (`version` 1.6.0).

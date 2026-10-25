# High-impact parity — API 1.5.0 / migration 021

Identity (phone OTP, usernames) intentionally omitted.

## Shipped

| Slice | API | Flutter |
| --- | --- | --- |
| Chat lists | `GET/POST /v1/lists`, `GET/DELETE /v1/lists/{id}` | Home → Lists |
| Scheduled messages/calls | `/v1/scheduled/*` + 30s flush ticker | Chat menu + Settings → Scheduled |
| Community events + RSVP | `/v1/communities/{id}/events*` | Community detail |
| Community announcements | `/v1/communities/{id}/announcements` | Community detail |
| Voice rooms | `/v1/voice-rooms*` | Chat → Voice room |
| Group calls + call links | `POST /v1/calls/group`, `/v1/calls/link*` | Chat menu |
| Channel reactions (+ media_id on posts) | `POST /v1/channels/posts/{id}/reactions` | Channel detail react |
| Status music / mention fields | status post body extras | Status composer music field |
| Companion sync | `GET /v1/sync/companion` | Session bootstrap |
| On-device translate | `POST /v1/translate` + client dictionary | Message → Translate |
| Per-chat media clear | `POST /v1/conversations/{id}/clear-media` | Chat info |
| Dual local accounts | client slots (max 2) | Settings → Accounts |

## Migrate

```
# apply 021_high_impact.sql then restart API
```

## Notes

- Call links use synthetic self-callee sessions + `link_token` (StartCall rejects caller==callee).
- Translate is pass-through server-side; client applies a tiny on-device dictionary stub.
- Dual accounts are local session slots only (not Meta multi-account sync).

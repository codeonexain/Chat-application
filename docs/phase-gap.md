# Gap parity — push tokens, calling, communities, stickers/GIF, P7 lite

**Status:** Product slice on API `1.2.0` (migration `018_gap_parity.sql`).

## Scope shipped

1. **Push tokens** — `PushTokenService` resolves FCM when configured / override pref; otherwise stable `relay-dev-{deviceId}`. Register/unregister path unchanged.
2. **Calling** — Flutter WebRTC (`flutter_webrtc`) creates real SDP offers/answers and trickle ICE against existing `/v1/calls` + WS `call.*` events. Default STUN servers always returned from API; optional TURN via `TURN_URLS`.
3. **Communities** — create/list/detail, members, link/unlink group conversations. Flutter tab in main shell.
4. **Stickers / GIF** — seeded emoji pack; composer picker; `message_type` `sticker` / `gif`. GIF search uses Tenor when `TENOR_API_KEY` is set, else curated URLs.
5. **Device link (QR lite)** — `POST /v1/devices/link-code` + `POST /v1/auth/device-link`. Devices settings shows code; auth screen redeems.
6. **P7 lite** — WS exponential backoff + jitter; `X-RateLimit-*` + `Retry-After` headers; load-shed `503` while health registry is draining.

## Out of scope (still deferred)

Phone OTP, full WhatsApp Channels broadcast, store-ready Firebase project wiring (`google-services.json`), TURN-required NAT scenarios without env TURN, full P7 chaos/k6 gate.

## Env

```
TENOR_API_KEY=...          # optional
TURN_URLS=turn:host:3478   # optional, comma-separated
TURN_USERNAME=...
TURN_CREDENTIAL=...
```

## Flutter FCM (store builds)

Add Firebase options + `google-services.json`, then wire `Firebase.initializeApp` in `main.dart` and replace `PushTokenService._loadFirebaseMessaging` with `FirebaseMessaging.instance.getToken`. Until then, set SharedPreferences key `relay_push_token_override` to a real FCM token for end-to-end push tests.

# Complete remaining gaps — API 1.4.0 / migration 020

## Shipped

1. **Camera QR device link** — Devices shows QR (`qr_flutter`); Auth → Scan link QR (`mobile_scanner`).
2. **Image sticker pack** — `relay-faces` Twemoji PNGs via `image_url`; picker + bubble render images.
3. **Firebase scaffold** — `lib/firebase_options.dart` + init in `main.dart` when `FIREBASE_*` dart-defines / FlutterFire values present; otherwise fail-closed to `relay-dev-*`.
4. **P7 smoke** — `scripts/p7_smoke.ps1`; `/v1/meta` includes `ws_connections`.
5. Android CAMERA + POST_NOTIFICATIONS permissions.

## Store Firebase

```
dart pub global activate flutterfire_cli
flutterfire configure
# places real firebase_options.dart + google-services.json
```

Or pass `--dart-define=FIREBASE_ANDROID_API_KEY=...` etc.

## Still intentionally out

Full P7 chaos/k8s gate, Meta Pay, phone OTP (rejected — email only).

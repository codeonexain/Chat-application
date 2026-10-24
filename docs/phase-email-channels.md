# Email OTP + Channels + FCM wire + P7 soft limits

**Status:** Product slice on API `1.3.0` (migration `019_email_otp_channels.sql`).

## Email OTP (no phone)

- `POST /v1/auth/otp/request` `{ email, purpose: signup|signin|verify }`
- `POST /v1/auth/otp/signup` — code + name/password → verified account + session
- `POST /v1/auth/otp/signin` — passwordless email code login
- `POST /v1/auth/otp/verify-email` (auth) — mark existing account verified
- Codes: 6 digits, 10 min TTL, max 5 attempts; hashed at rest
- Delivery: SMTP when `SMTP_HOST` (+ optional `SMTP_PORT/USER/PASS/FROM`) set; otherwise **dev log** of the code

Password signup/signin still work (toggle off “Use email OTP” in the app).

## Channels

- Create / discover / following / follow / unfollow / posts (owner-only broadcast)
- WS event `channel.post` to followers
- Flutter: Updates → Channels tab

## FCM client

- `firebase_core` + `firebase_messaging` attempted at bootstrap
- Without Firebase project / `google-services.json`, falls back to `relay-dev-*` or pref override `relay_push_token_override`

## P7 soft limits

- Max 5 WS connections per user (`Hub.CanAccept`)
- WS rejected while health registry draining
- Existing rate-limit headers + load-shed from prior slice

## Env

```
SMTP_HOST=smtp.example.com
SMTP_PORT=587
SMTP_USER=...
SMTP_PASS=...
SMTP_FROM=relay@example.com
```

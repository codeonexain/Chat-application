# Phase Settings + Auth (WhatsApp parity, no phone)

**Status:** Product slice on API `1.1.0` (migration `017_settings_auth.sql`).

Phone OTP / E.164 login remains **deferred**. Email + password is the identity.

## Auth

- Sign up / sign in / refresh / logout / logout-all (existing)
- `POST /v1/auth/password/change` — requires current password; revokes refresh tokens
- `POST /v1/auth/password/forgot` — always 200; logs reset token (dev mailer)
- `POST /v1/auth/password/reset` — one-shot token; revokes all devices
- `DELETE /v1/account` — body `{password}` required

## Settings hub (Flutter)

Nested screens: Account (profile + change password), Privacy (last seen / photo / groups / receipts), Notifications (quiet hours + times), Linked devices (revoke), Blocked (email discover), Storage (export + delete), About, Starred link. Sign out / Sign out all.

## Out of scope

Phone OTP, passkeys/2FA, QR multi-device pairing, production SMTP, staff RBAC.

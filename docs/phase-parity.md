# WhatsApp parity slices (2B → 9)

Shipped on Go API `0.5.0` + Flutter client (media bytes, push pipeline, envelopes, ICE, invites, P8/P7 bridge).

| Slice | Backend | App |
|---|---|---|
| **2A** | delete me/everyone, ticks, privacy read | long-press, ticks, refresh |
| **2B** | WS typing stop/edit/delete/react, star, forward, search `?q=`, reply preview, presence | realtime client, reply/react/star/forward/search, typing header |
| **2C** | mute/archive/pin/clear on members | chat menu |
| **4** | create group, add/remove members | API ready (`createGroup`) |
| **5** | media upload-url / complete / get | `ChatApi.createMedia` |
| **6** | push token register (logged dispatch) | `registerPush` |
| **3** | key bundle + prekeys + fetch peer bundle | `putKeyBundle` / `putPrekeys` |
| **9** | status feed/post/view, call invite/answer, disappearing | Status screen + voice call menu |

Migrations: `005`–`011`.

## App wiring (2026-10-24)

| Feature | UI entry |
|---|---|
| Groups | Home FAB group → New group |
| Members / block / disappearing | Chat info (ⓘ) |
| Media / docs / voice file | Paperclip in composer |
| Poll | Chat ⋮ → Create poll |
| Push + E2EE keys | Auto on `ChatController.loadFor` |
| Calls | Chat ⋮ voice/video; incoming banner Accept/Decline |
| Status view | Tap a status card |
| Starred | Home ★ |

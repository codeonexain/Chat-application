# Relay

A focused Flutter messaging app with local email/password auth.

## Structure

```
lib/
  main.dart
  app.dart
  core/theme/
  models/
  services/
  state/
  screens/
    splash/ auth/ home/ chat/ profile/ settings/
  widgets/
```

## Run

```bash
flutter pub get
flutter run
```

Auth and messages persist on-device via `shared_preferences`. No Firebase.

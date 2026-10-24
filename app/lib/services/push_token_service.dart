import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Resolves a push token for `/v1/push/tokens`.
///
/// Tries Firebase Messaging when available and initialized; otherwise uses a
/// stable device-scoped token so the register/unregister path still works in
/// local/dev builds without `google-services.json`.
class PushTokenService {
  PushTokenService({this.deviceId = 'local-device'});

  final String deviceId;

  static const _prefKey = 'relay_push_token_override';

  Future<({String provider, String token})> resolve() async {
    final prefs = await SharedPreferences.getInstance();
    final override = prefs.getString(_prefKey);
    if (override != null && override.isNotEmpty) {
      return (provider: kIsWeb ? 'web' : 'fcm', token: override);
    }

    final fcm = await _tryFirebaseToken();
    if (fcm != null && fcm.isNotEmpty) {
      return (provider: kIsWeb ? 'web' : 'fcm', token: fcm);
    }

    return (provider: kIsWeb ? 'web' : 'fcm', token: 'relay-dev-$deviceId');
  }

  Future<String?> _tryFirebaseToken() async {
    try {
      // Dynamic import path: keep compile green even when Firebase isn't
      // configured. Real store builds add firebase_core + options.
      // ignore: avoid_dynamic_calls
      final messaging = await _loadFirebaseMessaging();
      if (messaging == null) return null;
      return await messaging();
    } catch (e) {
      debugPrint('FCM token unavailable: $e');
      return null;
    }
  }

  /// Returns a zero-arg async function that yields the FCM token, or null.
  Future<Future<String?> Function()?> _loadFirebaseMessaging() async {
    // Intentionally not importing firebase_messaging at compile time until
    // Firebase options exist. Use override pref or relay-dev token.
    // When shipping with Firebase, replace this body with:
    //   await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    //   await FirebaseMessaging.instance.requestPermission();
    //   return () => FirebaseMessaging.instance.getToken();
    return null;
  }

  Future<void> setOverrideToken(String? token) async {
    final prefs = await SharedPreferences.getInstance();
    if (token == null || token.isEmpty) {
      await prefs.remove(_prefKey);
    } else {
      await prefs.setString(_prefKey, token);
    }
  }
}

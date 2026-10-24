import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Resolves a push token for `/v1/push/tokens`.
///
/// Tries Firebase Messaging when the app can initialize Firebase; otherwise
/// uses `relay_push_token_override` pref or a stable `relay-dev-{deviceId}`.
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
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission();
      return await messaging.getToken();
    } catch (e) {
      debugPrint('FCM token unavailable: $e');
      return null;
    }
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

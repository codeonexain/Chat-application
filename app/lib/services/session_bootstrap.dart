import 'package:flutter/foundation.dart';

import 'chat_api.dart';
import 'e2ee/e2ee_client.dart';

/// Registers push token + installs real Signal identity/prekeys after login.
class SessionBootstrap {
  SessionBootstrap(this._api, this._e2ee);

  final ChatApi _api;
  final E2EEClient _e2ee;

  Future<void> run({
    required String userId,
    required String deviceId,
  }) async {
    await Future.wait([
      _registerPush(deviceId),
      _installE2ee(userId, deviceId),
    ]);
  }

  Future<void> _registerPush(String deviceId) async {
    try {
      // Stable device-scoped placeholder until firebase_messaging is wired with real FCM.
      final token = 'relay-dev-$deviceId';
      await _api.registerPush(kIsWeb ? 'web' : 'fcm', token);
    } catch (e) {
      debugPrint('push register skipped: $e');
    }
  }

  Future<void> _installE2ee(String userId, String deviceId) async {
    try {
      await _e2ee.ensureInstalled(userId: userId, deviceId: deviceId);
    } catch (e) {
      debugPrint('e2ee install skipped: $e');
    }
  }
}

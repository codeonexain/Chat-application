import 'package:flutter/foundation.dart';

import 'chat_api.dart';
import 'e2ee/e2ee_client.dart';
import 'push_token_service.dart';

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
      _companionSync(),
    ]);
  }

  Future<void> _companionSync() async {
    try {
      final out = await _api.companionSync();
      debugPrint('companion sync cursor=${out['cursor']}');
    } catch (e) {
      debugPrint('companion sync skipped: $e');
    }
  }

  Future<void> _registerPush(String deviceId) async {
    try {
      final resolved = await PushTokenService(deviceId: deviceId).resolve();
      await _api.registerPush(resolved.provider, resolved.token);
      debugPrint('push registered provider=${resolved.provider}');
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

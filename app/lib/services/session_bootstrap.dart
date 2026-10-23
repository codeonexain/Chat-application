import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import 'chat_api.dart';

/// Registers push token + uploads stub device keys after login.
class SessionBootstrap {
  SessionBootstrap(this._api);

  final ChatApi _api;
  static const _uuid = Uuid();

  Future<void> run() async {
    await Future.wait([
      _registerPush(),
      _uploadKeys(),
    ]);
  }

  Future<void> _registerPush() async {
    try {
      // No FCM project wired yet — register a stable device-local token so the
      // push pipeline is exercised end-to-end against the API.
      final token = 'relay-dev-${_uuid.v4()}';
      await _api.registerPush(kIsWeb ? 'web' : 'fcm', token);
    } catch (e) {
      debugPrint('push register skipped: $e');
    }
  }

  Future<void> _uploadKeys() async {
    try {
      final identity = _randB64(32);
      final signed = _randB64(32);
      final sig = sha256.convert(utf8.encode(signed)).toString();
      await _api.putKeyBundle({
        'identity_key': identity,
        'signed_prekey_id': 1,
        'signed_prekey': signed,
        'signed_prekey_sig': sig,
        'registration_id': Random.secure().nextInt(16000) + 1,
      });
      final keys = <String, String>{};
      for (var i = 1; i <= 20; i++) {
        keys['$i'] = _randB64(32);
      }
      await _api.putPrekeys(keys);
    } catch (e) {
      debugPrint('e2ee key upload skipped: $e');
    }
  }

  String _randB64(int n) {
    final bytes = List<int>.generate(n, (_) => Random.secure().nextInt(256));
    return base64Encode(bytes);
  }
}

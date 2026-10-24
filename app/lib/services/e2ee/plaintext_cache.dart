import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Short-lived local plaintext for messages this device just sent.
class PlaintextCache {
  static const _key = 'relay.e2ee.plaintext_cache';
  static const _max = 400;

  static Future<void> put(String messageId, String body) async {
    final prefs = await SharedPreferences.getInstance();
    final map = Map<String, String>.from(
      jsonDecode(prefs.getString(_key) ?? '{}') as Map? ?? {},
    );
    map[messageId] = body;
    while (map.length > _max) {
      map.remove(map.keys.first);
    }
    await prefs.setString(_key, jsonEncode(map));
  }

  static Future<String?> get(String messageId) async {
    final prefs = await SharedPreferences.getInstance();
    final map = jsonDecode(prefs.getString(_key) ?? '{}') as Map? ?? {};
    final v = map[messageId];
    return v is String ? v : null;
  }
}

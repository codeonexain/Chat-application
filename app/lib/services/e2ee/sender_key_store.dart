import 'dart:convert';

import 'package:libsignal_protocol_dart/libsignal_protocol_dart.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists group sender-key state so SKDM doesn't need re-distribute after restart.
class PersistentSenderKeyStore extends SenderKeyStore {
  PersistentSenderKeyStore._(this._prefs, this._prefix);

  final SharedPreferences _prefs;
  final String _prefix;
  final InMemorySenderKeyStore _mem = InMemorySenderKeyStore();
  final Map<String, String> _snapshots = {};

  static Future<PersistentSenderKeyStore> open(
    String userId,
    String deviceId,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final store = PersistentSenderKeyStore._(
      prefs,
      'relay.e2ee.$userId.$deviceId.sender_keys',
    );
    await store._hydrate();
    return store;
  }

  Future<void> _hydrate() async {
    final raw = _prefs.getString(_prefix);
    if (raw == null || raw.isEmpty) return;
    final map = jsonDecode(raw) as Map<String, dynamic>;
    for (final e in map.entries) {
      final name = _parseName(e.key);
      if (name == null) continue;
      final record =
          SenderKeyRecord.fromSerialized(base64Decode(e.value as String));
      await _mem.storeSenderKey(name, record);
      _snapshots[e.key] = e.value as String;
    }
  }

  Future<void> _flush() async {
    await _prefs.setString(_prefix, jsonEncode(_snapshots));
  }

  SenderKeyName? _parseName(String key) {
    // groupId::userId::deviceId
    final parts = key.split('::');
    if (parts.length != 3) return null;
    final deviceId = int.tryParse(parts[2]);
    if (deviceId == null) return null;
    return SenderKeyName(parts[0], SignalProtocolAddress(parts[1], deviceId));
  }

  @override
  Future<SenderKeyRecord> loadSenderKey(SenderKeyName senderKeyName) =>
      _mem.loadSenderKey(senderKeyName);

  @override
  Future<void> storeSenderKey(
    SenderKeyName senderKeyName,
    SenderKeyRecord record,
  ) async {
    await _mem.storeSenderKey(senderKeyName, record);
    _snapshots[senderKeyName.serialize()] = base64Encode(record.serialize());
    await _flush();
  }

  /// Opaque map for encrypted backup snapshots.
  Map<String, String> exportSnapshots() => Map<String, String>.from(_snapshots);

  Future<void> importSnapshots(Map<String, String> snapshots) async {
    _snapshots
      ..clear()
      ..addAll(snapshots);
    for (final e in snapshots.entries) {
      final name = _parseName(e.key);
      if (name == null) continue;
      await _mem.storeSenderKey(
        name,
        SenderKeyRecord.fromSerialized(base64Decode(e.value)),
      );
    }
    await _flush();
  }
}

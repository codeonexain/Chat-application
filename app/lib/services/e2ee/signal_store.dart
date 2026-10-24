import 'dart:convert';

import 'package:libsignal_protocol_dart/libsignal_protocol_dart.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persistent Signal protocol store backed by SharedPreferences.
class PersistentSignalStore implements SignalProtocolStore {
  PersistentSignalStore._(
    this._prefs,
    this._prefix,
    this._identity,
    this._registrationId,
  );

  final SharedPreferences _prefs;
  final String _prefix;
  final IdentityKeyPair _identity;
  final int _registrationId;

  final InMemorySessionStore _sessions = InMemorySessionStore();
  final InMemoryPreKeyStore _preKeys = InMemoryPreKeyStore();
  final InMemorySignedPreKeyStore _signed = InMemorySignedPreKeyStore();
  late final InMemoryIdentityKeyStore _identities =
      InMemoryIdentityKeyStore(_identity, _registrationId);

  final Map<String, String> _preKeySnapshots = {};
  final Map<String, String> _signedSnapshots = {};
  final Map<String, String> _sessionSnapshots = {};
  final Map<String, String> _trustedSnapshots = {};

  static Future<PersistentSignalStore> open(
    String userId,
    String deviceId,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final prefix = 'relay.e2ee.$userId.$deviceId';
    final existing = prefs.getString('$prefix.identity_pair');
    late IdentityKeyPair identity;
    late int registrationId;
    if (existing != null) {
      identity = IdentityKeyPair.fromSerialized(base64Decode(existing));
      registrationId =
          prefs.getInt('$prefix.registration_id') ?? generateRegistrationId(false);
    } else {
      identity = generateIdentityKeyPair();
      registrationId = generateRegistrationId(false);
      await prefs.setString(
        '$prefix.identity_pair',
        base64Encode(identity.serialize()),
      );
      await prefs.setInt('$prefix.registration_id', registrationId);
    }
    final store = PersistentSignalStore._(prefs, prefix, identity, registrationId);
    await store._hydrate();
    return store;
  }

  IdentityKeyPair get identityKeyPair => _identity;
  int get registrationId => _registrationId;

  String identityPublicB64() => base64Encode(_identity.getPublicKey().serialize());

  Future<void> _hydrate() async {
    final preRaw = _prefs.getString('$_prefix.prekeys');
    if (preRaw != null) {
      final map = jsonDecode(preRaw) as Map<String, dynamic>;
      for (final e in map.entries) {
        final rec = PreKeyRecord.fromBuffer(base64Decode(e.value as String));
        await _preKeys.storePreKey(rec.id, rec);
        _preKeySnapshots[e.key] = e.value as String;
      }
    }
    final signedRaw = _prefs.getString('$_prefix.signed_prekeys');
    if (signedRaw != null) {
      final map = jsonDecode(signedRaw) as Map<String, dynamic>;
      for (final e in map.entries) {
        final rec =
            SignedPreKeyRecord.fromSerialized(base64Decode(e.value as String));
        await _signed.storeSignedPreKey(rec.id, rec);
        _signedSnapshots[e.key] = e.value as String;
      }
    }
    final sessRaw = _prefs.getString('$_prefix.sessions');
    if (sessRaw != null) {
      final map = jsonDecode(sessRaw) as Map<String, dynamic>;
      for (final e in map.entries) {
        final parts = e.key.split('|');
        if (parts.length != 2) continue;
        final addr = SignalProtocolAddress(parts[0], int.parse(parts[1]));
        await _sessions.storeSession(
          addr,
          SessionRecord.fromSerialized(base64Decode(e.value as String)),
        );
        _sessionSnapshots[e.key] = e.value as String;
      }
    }
    final trustedRaw = _prefs.getString('$_prefix.trusted');
    if (trustedRaw != null) {
      final map = jsonDecode(trustedRaw) as Map<String, dynamic>;
      for (final e in map.entries) {
        final parts = e.key.split('|');
        if (parts.length != 2) continue;
        final addr = SignalProtocolAddress(parts[0], int.parse(parts[1]));
        final ik = IdentityKey.fromBytes(base64Decode(e.value as String), 0);
        await _identities.saveIdentity(addr, ik);
        _trustedSnapshots[e.key] = e.value as String;
      }
    }
  }

  Future<void> _flush() async {
    await _prefs.setString('$_prefix.prekeys', jsonEncode(_preKeySnapshots));
    await _prefs.setString(
      '$_prefix.signed_prekeys',
      jsonEncode(_signedSnapshots),
    );
    await _prefs.setString('$_prefix.sessions', jsonEncode(_sessionSnapshots));
    await _prefs.setString('$_prefix.trusted', jsonEncode(_trustedSnapshots));
  }

  /// Full local crypto state for passphrase-wrapped backup.
  Map<String, dynamic> exportSnapshot() {
    return {
      'identity_pair':
          _prefs.getString('$_prefix.identity_pair') ??
          base64Encode(_identity.serialize()),
      'registration_id': _registrationId,
      'prekeys': Map<String, String>.from(_preKeySnapshots),
      'signed_prekeys': Map<String, String>.from(_signedSnapshots),
      'sessions': Map<String, String>.from(_sessionSnapshots),
      'trusted': Map<String, String>.from(_trustedSnapshots),
    };
  }

  /// Replace local store from a previously exported snapshot (same user/device).
  Future<void> importSnapshot(Map<String, dynamic> snap) async {
    final pair = snap['identity_pair'] as String?;
    if (pair != null && pair.isNotEmpty) {
      await _prefs.setString('$_prefix.identity_pair', pair);
    }
    final reg = snap['registration_id'];
    if (reg is int) {
      await _prefs.setInt('$_prefix.registration_id', reg);
    }
    _preKeySnapshots
      ..clear()
      ..addAll(
        (snap['prekeys'] as Map? ?? {}).map(
          (k, v) => MapEntry('$k', '$v'),
        ),
      );
    _signedSnapshots
      ..clear()
      ..addAll(
        (snap['signed_prekeys'] as Map? ?? {}).map(
          (k, v) => MapEntry('$k', '$v'),
        ),
      );
    _sessionSnapshots
      ..clear()
      ..addAll(
        (snap['sessions'] as Map? ?? {}).map(
          (k, v) => MapEntry('$k', '$v'),
        ),
      );
    _trustedSnapshots
      ..clear()
      ..addAll(
        (snap['trusted'] as Map? ?? {}).map(
          (k, v) => MapEntry('$k', '$v'),
        ),
      );
    await _flush();
  }

  Future<SignedPreKeyRecord?> activeSignedPreKey() async {
    final keys = await _signed.loadSignedPreKeys();
    if (keys.isEmpty) return null;
    keys.sort((a, b) => a.id.compareTo(b.id));
    return keys.last;
  }

  Future<bool> hasPreKeys() async {
    // Probe a few known ids after install (1..N).
    for (var i = 1; i <= 5; i++) {
      if (await _preKeys.containsPreKey(i)) return true;
    }
    return _preKeySnapshots.isNotEmpty;
  }

  // --- SignalProtocolStore ---

  @override
  Future<IdentityKeyPair> getIdentityKeyPair() async => _identity;

  @override
  Future<int> getLocalRegistrationId() async => _registrationId;

  @override
  Future<bool> saveIdentity(
    SignalProtocolAddress address,
    IdentityKey? identityKey,
  ) async {
    final ok = await _identities.saveIdentity(address, identityKey);
    if (identityKey != null) {
      _trustedSnapshots['${address.getName()}|${address.getDeviceId()}'] =
          base64Encode(identityKey.serialize());
      await _flush();
    }
    return ok;
  }

  @override
  Future<bool> isTrustedIdentity(
    SignalProtocolAddress address,
    IdentityKey? identityKey,
    Direction direction,
  ) =>
      _identities.isTrustedIdentity(address, identityKey, direction);

  @override
  Future<IdentityKey?> getIdentity(SignalProtocolAddress address) =>
      _identities.getIdentity(address);

  @override
  Future<PreKeyRecord> loadPreKey(int preKeyId) => _preKeys.loadPreKey(preKeyId);

  @override
  Future<void> storePreKey(int preKeyId, PreKeyRecord record) async {
    await _preKeys.storePreKey(preKeyId, record);
    _preKeySnapshots['$preKeyId'] = base64Encode(record.serialize());
    await _flush();
  }

  @override
  Future<bool> containsPreKey(int preKeyId) => _preKeys.containsPreKey(preKeyId);

  @override
  Future<void> removePreKey(int preKeyId) async {
    await _preKeys.removePreKey(preKeyId);
    _preKeySnapshots.remove('$preKeyId');
    await _flush();
  }

  @override
  Future<SessionRecord> loadSession(SignalProtocolAddress address) =>
      _sessions.loadSession(address);

  @override
  Future<List<int>> getSubDeviceSessions(String name) =>
      _sessions.getSubDeviceSessions(name);

  @override
  Future<void> storeSession(
    SignalProtocolAddress address,
    SessionRecord record,
  ) async {
    await _sessions.storeSession(address, record);
    _sessionSnapshots['${address.getName()}|${address.getDeviceId()}'] =
        base64Encode(record.serialize());
    await _flush();
  }

  @override
  Future<bool> containsSession(SignalProtocolAddress address) =>
      _sessions.containsSession(address);

  @override
  Future<void> deleteSession(SignalProtocolAddress address) async {
    await _sessions.deleteSession(address);
    _sessionSnapshots.remove('${address.getName()}|${address.getDeviceId()}');
    await _flush();
  }

  @override
  Future<void> deleteAllSessions(String name) async {
    await _sessions.deleteAllSessions(name);
    _sessionSnapshots.removeWhere((k, _) => k.startsWith('$name|'));
    await _flush();
  }

  @override
  Future<SignedPreKeyRecord> loadSignedPreKey(int signedPreKeyId) =>
      _signed.loadSignedPreKey(signedPreKeyId);

  @override
  Future<List<SignedPreKeyRecord>> loadSignedPreKeys() =>
      _signed.loadSignedPreKeys();

  @override
  Future<void> storeSignedPreKey(
    int signedPreKeyId,
    SignedPreKeyRecord record,
  ) async {
    await _signed.storeSignedPreKey(signedPreKeyId, record);
    _signedSnapshots['$signedPreKeyId'] = base64Encode(record.serialize());
    await _flush();
  }

  @override
  Future<bool> containsSignedPreKey(int signedPreKeyId) =>
      _signed.containsSignedPreKey(signedPreKeyId);

  @override
  Future<void> removeSignedPreKey(int signedPreKeyId) async {
    await _signed.removeSignedPreKey(signedPreKeyId);
    _signedSnapshots.remove('$signedPreKeyId');
    await _flush();
  }
}

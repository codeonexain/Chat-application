import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:libsignal_protocol_dart/libsignal_protocol_dart.dart';

import '../chat_api.dart';
import 'signal_store.dart';

/// Client-side Signal Protocol E2EE for Relay (ADR 0001).
class E2EEClient {
  E2EEClient(this._api);

  final ChatApi _api;
  PersistentSignalStore? _store;
  String? _userId;
  String? _deviceId;
  int _signedPreKeyId = 1;

  bool get ready => _store != null;

  Future<void> ensureInstalled({
    required String userId,
    required String deviceId,
  }) async {
    if (_store != null && _userId == userId && _deviceId == deviceId) {
      return;
    }
    _userId = userId;
    _deviceId = deviceId;
    _store = await PersistentSignalStore.open(userId, deviceId);
    await _ensureLocalKeysUploaded();
  }

  Future<void> _ensureLocalKeysUploaded() async {
    final store = _store!;
    var signed = await store.activeSignedPreKey();
    if (signed == null) {
      signed = generateSignedPreKey(store.identityKeyPair, _signedPreKeyId);
      await store.storeSignedPreKey(signed.id, signed);
    }
    final hasPre = await store.hasPreKeys();
    if (!hasPre) {
      final preKeys = generatePreKeys(1, 100);
      final upload = <String, String>{};
      for (final p in preKeys) {
        await store.storePreKey(p.id, p);
        upload['${p.id}'] =
            base64Encode(p.getKeyPair().publicKey.serialize());
      }
      await _api.putKeyBundle({
        'identity_key': store.identityPublicB64(),
        'signed_prekey_id': signed.id,
        'signed_prekey':
            base64Encode(signed.getKeyPair().publicKey.serialize()),
        'signed_prekey_sig': base64Encode(signed.signature),
        'registration_id': store.registrationId,
      });
      await _api.putPrekeys(upload);
    } else {
      // Refresh public bundle on login so server has current material.
      await _api.putKeyBundle({
        'identity_key': store.identityPublicB64(),
        'signed_prekey_id': signed.id,
        'signed_prekey':
            base64Encode(signed.getKeyPair().publicKey.serialize()),
        'signed_prekey_sig': base64Encode(signed.signature),
        'registration_id': store.registrationId,
      });
    }
  }

  /// Encrypt plaintext for all of [peerUserId]'s devices. Returns envelope bytes.
  Future<Uint8List> encryptForUser(String peerUserId, String plaintext) async {
    final store = _store;
    if (store == null) {
      throw StateError('E2EE not installed');
    }
    final bundles = await _api.getKeyBundlesForEncrypt(peerUserId);
    if (bundles.isEmpty) {
      throw StateError('peer has no key bundles');
    }
    final parts = <Map<String, dynamic>>[];
    final plain = Uint8List.fromList(utf8.encode(plaintext));
    for (final b in bundles) {
      final regId = b['registration_id'] as int? ?? 0;
      final deviceUuid = b['device_id'] as String? ?? '';
      if (regId <= 0) continue;
      final addr = SignalProtocolAddress(peerUserId, regId);
      await _ensureSession(addr, b);
      final cipher = SessionCipher.fromStore(store, addr);
      final ct = await cipher.encrypt(plain);
      parts.add({
        'dest_user_id': peerUserId,
        'dest_device_id': deviceUuid,
        'dest_registration_id': regId,
        'sender_registration_id': store.registrationId,
        'msg_type': ct.getType(),
        'body': base64Encode(ct.serialize()),
      });
    }
    if (parts.isEmpty) {
      throw StateError('failed to encrypt for any peer device');
    }
    final envelope = {
      'v': 1,
      'content_type': 'text/plain',
      'parts': parts,
    };
    return Uint8List.fromList(utf8.encode(jsonEncode(envelope)));
  }

  Future<void> _ensureSession(
    SignalProtocolAddress addr,
    Map<String, dynamic> bundle,
  ) async {
    final store = _store!;
    if (await store.containsSession(addr)) return;

    final identity = IdentityKey.fromBytes(
      base64Decode(bundle['identity_key'] as String),
      0,
    );
    final signedPub = Curve.decodePoint(
      base64Decode(bundle['signed_prekey'] as String),
      0,
    );
    final signedSig = base64Decode(bundle['signed_prekey_sig'] as String);
    final signedId = bundle['signed_prekey_id'] as int? ?? 1;
    final regId = bundle['registration_id'] as int;

    int? preKeyId;
    ECPublicKey? preKeyPub;
    final otk = bundle['one_time_prekey'];
    if (otk is Map) {
      preKeyId = otk['key_id'] as int?;
      final pub = otk['public_key'] as String?;
      if (pub != null) {
        preKeyPub = Curve.decodePoint(base64Decode(pub), 0);
      }
    }

    final preKeyBundle = PreKeyBundle(
      regId,
      addr.getDeviceId(),
      preKeyId,
      preKeyPub,
      signedId,
      signedPub,
      signedSig,
      identity,
    );
    final builder = SessionBuilder.fromSignalStore(store, addr);
    await builder.processPreKeyBundle(preKeyBundle);
  }

  /// Decrypt envelope for this device; returns plaintext or null if no matching part.
  Future<String?> decryptEnvelope({
    required String senderUserId,
    required Uint8List envelopeBytes,
  }) async {
    final store = _store;
    if (store == null) return null;
    try {
      final envelope =
          jsonDecode(utf8.decode(envelopeBytes)) as Map<String, dynamic>;
      final parts = (envelope['parts'] as List<dynamic>? ?? [])
          .cast<Map<String, dynamic>>();
      final myReg = store.registrationId;
      Map<String, dynamic>? mine;
      for (final p in parts) {
        final dest = p['dest_registration_id'] as int? ??
            p['registration_id'] as int?;
        if (dest == myReg) {
          mine = p;
          break;
        }
      }
      mine ??= parts.length == 1 ? parts.first : null;
      if (mine == null) return null;

      final senderReg = mine['sender_registration_id'] as int? ?? 1;
      final addr = SignalProtocolAddress(senderUserId, senderReg);
      final msgType = mine['msg_type'] as int? ?? CiphertextMessage.whisperType;
      final body = base64Decode(mine['body'] as String);
      final cipher = SessionCipher.fromStore(store, addr);
      late Uint8List plain;
      if (msgType == CiphertextMessage.prekeyType) {
        plain = await cipher.decryptWithCallback(
          PreKeySignalMessage(body),
          null,
        );
      } else {
        plain = await cipher.decryptFromSignalWithCallback(
          SignalMessage.fromSerialized(body),
          null,
        );
      }
      return utf8.decode(plain);
    } catch (e, st) {
      debugPrint('e2ee decrypt failed: $e\n$st');
      return null;
    }
  }

  Future<String> safetyNumber(String peerUserId, String peerIdentityB64) async {
    final store = _store;
    if (store == null) return '';
    final local = store.identityKeyPair.getPublicKey();
    final remote = IdentityKey.fromBytes(base64Decode(peerIdentityB64), 0);
    final gen = NumericFingerprintGenerator(5200);
    final fp = gen.createFor(
      1,
      Uint8List.fromList(utf8.encode(_userId ?? '')),
      local,
      Uint8List.fromList(utf8.encode(peerUserId)),
      remote,
    );
    return fp.displayableFingerprint.getDisplayText();
  }
}

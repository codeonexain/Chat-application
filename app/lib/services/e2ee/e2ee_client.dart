import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:libsignal_protocol_dart/libsignal_protocol_dart.dart';

import '../chat_api.dart';
import 'plaintext_cache.dart';
import 'self_seal.dart';
import 'sender_key_store.dart';
import 'signal_store.dart';

/// Result of decrypting a chat envelope (text + optional media key material).
class DecryptResult {
  const DecryptResult({
    required this.body,
    this.mediaKey,
    this.mediaNonce,
    this.mediaContentType,
  });

  final String body;
  final String? mediaKey;
  final String? mediaNonce;
  final String? mediaContentType;

  bool get hasMediaKeys =>
      mediaKey != null &&
      mediaKey!.isNotEmpty &&
      mediaNonce != null &&
      mediaNonce!.isNotEmpty;
}

/// Client-side Signal Protocol E2EE for Relay (ADR 0001).
class E2EEClient {
  E2EEClient(this._api);

  final ChatApi _api;
  PersistentSignalStore? _store;
  PersistentSenderKeyStore? _senderKeys;
  SelfSeal? _selfSeal;
  String? _userId;
  String? _deviceId;
  final int _signedPreKeyId = 1;

  bool get ready => _store != null;
  int? get registrationId => _store?.registrationId;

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
    _senderKeys = await PersistentSenderKeyStore.open(userId, deviceId);
    _selfSeal = SelfSeal(_store!.identityKeyPair.getPrivateKey().serialize());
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

  /// Encrypt for every listed user (peers + own other devices).
  Future<Uint8List> encryptForUsers(
    List<String> userIds,
    String plaintext, {
    String contentType = 'text/plain',
    Map<String, dynamic>? extra,
  }) async {
    final store = _store;
    if (store == null) throw StateError('E2EE not installed');
    final parts = <Map<String, dynamic>>[];
    final plain = Uint8List.fromList(utf8.encode(plaintext));
    final targets = {...userIds};
    if (_userId != null) targets.add(_userId!);

    for (final uid in targets) {
      final bundles = await _api.getKeyBundlesForEncrypt(uid);
      for (final b in bundles) {
        final regId = b['registration_id'] as int? ?? 0;
        final deviceUuid = b['device_id'] as String? ?? '';
        if (regId <= 0) continue;
        // Skip encrypting to this exact device — we keep plaintext locally + self_seal.
        if (uid == _userId && regId == store.registrationId) continue;
        final addr = SignalProtocolAddress(uid, regId);
        await _ensureSession(addr, b);
        final cipher = SessionCipher.fromStore(store, addr);
        final ct = await cipher.encrypt(plain);
        parts.add({
          'dest_user_id': uid,
          'dest_device_id': deviceUuid,
          'dest_registration_id': regId,
          'sender_registration_id': store.registrationId,
          'msg_type': ct.getType(),
          'body': base64Encode(ct.serialize()),
        });
      }
    }

    final envelope = <String, dynamic>{
      'v': 1,
      'content_type': contentType,
      'parts': parts,
      'self_seal': _selfSeal?.seal(plaintext),
      if (extra != null) ...extra,
    };
    if (parts.isEmpty && envelope['self_seal'] == null) {
      throw StateError('failed to encrypt for any device');
    }
    return Uint8List.fromList(utf8.encode(jsonEncode(envelope)));
  }

  Future<Uint8List> encryptForUser(String peerUserId, String plaintext) =>
      encryptForUsers([peerUserId], plaintext);

  /// Group message via sender keys. Distributes SKDM pairwise then encrypts once.
  Future<Uint8List> encryptForGroup({
    required String conversationId,
    required List<String> memberIds,
    required String plaintext,
  }) async {
    final store = _store;
    final senderKeys = _senderKeys;
    if (store == null || senderKeys == null || _userId == null) {
      throw StateError('E2EE not installed');
    }
    final myAddr = SignalProtocolAddress(_userId!, store.registrationId);
    final groupSender = SenderKeyName(conversationId, myAddr);
    final builder = GroupSessionBuilder(senderKeys);
    final skdm = await builder.create(groupSender);
    final skdmBytes = skdm.serialize();

    // Pairwise-wrap SKDM for each other member (and own other devices).
    final skdmParts = <Map<String, dynamic>>[];
    final targets = {...memberIds}..remove(_userId);
    if (_userId != null) targets.add(_userId!);
    for (final uid in targets) {
      final bundles = await _api.getKeyBundlesForEncrypt(uid);
      for (final b in bundles) {
        final regId = b['registration_id'] as int? ?? 0;
        if (regId <= 0) continue;
        if (uid == _userId && regId == store.registrationId) continue;
        final addr = SignalProtocolAddress(uid, regId);
        await _ensureSession(addr, b);
        final cipher = SessionCipher.fromStore(store, addr);
        final ct = await cipher.encrypt(skdmBytes);
        skdmParts.add({
          'dest_user_id': uid,
          'dest_registration_id': regId,
          'sender_registration_id': store.registrationId,
          'msg_type': ct.getType(),
          'body': base64Encode(ct.serialize()),
        });
      }
    }

    final groupCipher = GroupCipher(senderKeys, groupSender);
    final body = await groupCipher.encrypt(Uint8List.fromList(utf8.encode(plaintext)));

    final envelope = {
      'v': 2,
      'kind': 'group_text',
      'conversation_id': conversationId,
      'sender_registration_id': store.registrationId,
      'skdm_parts': skdmParts,
      'body': base64Encode(body),
      'self_seal': _selfSeal?.seal(plaintext),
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
    final sessionBuilder = SessionBuilder.fromSignalStore(store, addr);
    await sessionBuilder.processPreKeyBundle(preKeyBundle);
  }

  Future<String?> decryptEnvelope({
    required String senderUserId,
    required Uint8List envelopeBytes,
    String? messageId,
  }) async {
    final full = await decryptEnvelopeFull(
      senderUserId: senderUserId,
      envelopeBytes: envelopeBytes,
      messageId: messageId,
    );
    return full?.body;
  }

  Future<DecryptResult?> decryptEnvelopeFull({
    required String senderUserId,
    required Uint8List envelopeBytes,
    String? messageId,
  }) async {
    final store = _store;
    if (store == null) return null;
    if (messageId != null) {
      final cached = await PlaintextCache.get(messageId);
      if (cached != null) {
        return _withMedia(cached, envelopeBytes);
      }
    }
    try {
      final envelope =
          jsonDecode(utf8.decode(envelopeBytes)) as Map<String, dynamic>;

      String? body;
      final self = envelope['self_seal'];
      if (self is Map<String, dynamic> && _selfSeal != null) {
        body = _selfSeal!.open(self);
      }

      if (body == null) {
        final v = envelope['v'] as int? ?? 1;
        if (v == 2 && envelope['kind'] == 'group_text') {
          body = await _decryptGroup(senderUserId, envelope);
        } else {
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
          body = await _decryptPairwise(addr, mine);
        }
      }
      if (body == null) return null;
      return _resultFromEnvelope(body, envelope);
    } catch (e, st) {
      debugPrint('e2ee decrypt failed: $e\n$st');
      return null;
    }
  }

  DecryptResult _resultFromEnvelope(String body, Map<String, dynamic> envelope) {
    final media = envelope['media'];
    if (media is Map) {
      return DecryptResult(
        body: body,
        mediaKey: media['key'] as String?,
        mediaNonce: media['nonce'] as String?,
        mediaContentType: media['content_type'] as String?,
      );
    }
    return DecryptResult(body: body);
  }

  DecryptResult _withMedia(String body, Uint8List envelopeBytes) {
    try {
      final envelope =
          jsonDecode(utf8.decode(envelopeBytes)) as Map<String, dynamic>;
      return _resultFromEnvelope(body, envelope);
    } catch (_) {
      return DecryptResult(body: body);
    }
  }

  Future<String?> _decryptPairwise(
    SignalProtocolAddress addr,
    Map<String, dynamic> part,
  ) async {
    final store = _store!;
    final msgType = part['msg_type'] as int? ?? CiphertextMessage.whisperType;
    final body = base64Decode(part['body'] as String);
    final cipher = SessionCipher.fromStore(store, addr);
    late Uint8List plain;
    if (msgType == CiphertextMessage.prekeyType) {
      plain = await cipher.decryptWithCallback(PreKeySignalMessage(body), null);
    } else {
      plain = await cipher.decryptFromSignalWithCallback(
        SignalMessage.fromSerialized(body),
        null,
      );
    }
    return utf8.decode(plain);
  }

  Future<String?> _decryptGroup(
    String senderUserId,
    Map<String, dynamic> envelope,
  ) async {
    final store = _store;
    final senderKeys = _senderKeys;
    if (store == null || senderKeys == null) return null;
    final convId = envelope['conversation_id'] as String? ?? '';
    final senderReg = envelope['sender_registration_id'] as int? ?? 1;
    final senderAddr = SignalProtocolAddress(senderUserId, senderReg);
    final groupSender = SenderKeyName(convId, senderAddr);

    // Process any SKDM wrapped for us.
    final skdmParts = (envelope['skdm_parts'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();
    final myReg = store.registrationId;
    for (final p in skdmParts) {
      final dest = p['dest_registration_id'] as int?;
      if (dest != null && dest != myReg) continue;
      final skdmSenderReg = p['sender_registration_id'] as int? ?? senderReg;
      final addr = SignalProtocolAddress(senderUserId, skdmSenderReg);
      final raw = await _decryptPairwiseBytes(addr, p);
      if (raw == null) continue;
      final wrapper = SenderKeyDistributionMessageWrapper.fromSerialized(raw);
      await GroupSessionBuilder(senderKeys).process(groupSender, wrapper);
    }

    final body = base64Decode(envelope['body'] as String);
    final plain = await GroupCipher(senderKeys, groupSender).decrypt(body);
    return utf8.decode(plain);
  }

  Future<Uint8List?> _decryptPairwiseBytes(
    SignalProtocolAddress addr,
    Map<String, dynamic> part,
  ) async {
    try {
      final store = _store!;
      final msgType = part['msg_type'] as int? ?? CiphertextMessage.whisperType;
      final body = base64Decode(part['body'] as String);
      final cipher = SessionCipher.fromStore(store, addr);
      if (msgType == CiphertextMessage.prekeyType) {
        return cipher.decryptWithCallback(PreKeySignalMessage(body), null);
      }
      return cipher.decryptFromSignalWithCallback(
        SignalMessage.fromSerialized(body),
        null,
      );
    } catch (e) {
      debugPrint('skdm unwrap failed: $e');
      return null;
    }
  }

  Future<void> rememberPlaintext(String messageId, String body) =>
      PlaintextCache.put(messageId, body);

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

  /// Encrypt media bytes; returns ciphertext + key material for the chat envelope.
  ({Uint8List ciphertext, String keyB64, String nonceB64}) sealMedia(
    Uint8List bytes,
  ) =>
      MediaSeal.seal(bytes);

  Uint8List? openMedia(Uint8List ciphertext, String keyB64, String nonceB64) =>
      MediaSeal.open(ciphertext, keyB64, nonceB64);

  /// Upload a passphrase-wrapped snapshot of the local Signal + sender-key stores.
  Future<void> uploadEncryptedBackup({
    required String passphrase,
    String label = 'device-keys',
  }) async {
    final store = _store;
    final senderKeys = _senderKeys;
    if (store == null || passphrase.trim().isEmpty) {
      throw StateError('E2EE not ready or empty passphrase');
    }
    final snapshot = jsonEncode({
      'v': 1,
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'user_id': _userId,
      'device_id': _deviceId,
      'signal': store.exportSnapshot(),
      'sender_keys': senderKeys?.exportSnapshots() ?? {},
    });
    final sealed = PassphraseSeal.seal(passphrase, snapshot);
    final bytes = Uint8List.fromList(utf8.encode(jsonEncode(sealed)));
    final created = await _api.createBackup(
      contentType: 'application/relay-backup+json',
      label: label,
    );
    final uploadUrl = created['upload_url'] as String? ?? '';
    final id = created['id'] as String;
    await _api.uploadBackupBytes(
      uploadUrl.isNotEmpty ? uploadUrl : '/v1/backups/$id/upload',
      bytes,
      'application/relay-backup+json',
    );
  }

  /// Download latest backup and restore Signal state when passphrase matches.
  Future<bool> restoreEncryptedBackup({required String passphrase}) async {
    if (_userId == null || _deviceId == null) return false;
    final latest = await _api.latestBackup();
    final id = latest['id'] as String?;
    if (id == null || id.isEmpty) return false;
    final raw = await _api.downloadBackupBytes(id);
    final sealed = jsonDecode(utf8.decode(raw)) as Map<String, dynamic>;
    final opened = PassphraseSeal.open(passphrase, sealed);
    if (opened == null) return false;
    final snap = jsonDecode(opened) as Map<String, dynamic>;
    final signal = snap['signal'];
    if (signal is! Map) return false;
    _store = await PersistentSignalStore.open(_userId!, _deviceId!);
    await _store!.importSnapshot(Map<String, dynamic>.from(signal));
    // Re-open so identity/registration match imported snapshot.
    _store = await PersistentSignalStore.open(_userId!, _deviceId!);
    _senderKeys = await PersistentSenderKeyStore.open(_userId!, _deviceId!);
    final sk = snap['sender_keys'];
    if (sk is Map) {
      await _senderKeys!.importSnapshots(
        sk.map((k, v) => MapEntry('$k', '$v')),
      );
    }
    _selfSeal = SelfSeal(_store!.identityKeyPair.getPrivateKey().serialize());
    await _ensureLocalKeysUploaded();
    return true;
  }
}

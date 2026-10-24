import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pointycastle/export.dart';

/// Device-family seal so the sender (any of their devices with the identity)
/// can recover plaintext after reload without a pairwise session to self.
class SelfSeal {
  SelfSeal(this._identityPrivate);

  final Uint8List _identityPrivate;

  Uint8List get _key {
    final digest = sha256.convert([..._identityPrivate, ...utf8.encode('relay-self-seal-v1')]);
    return Uint8List.fromList(digest.bytes);
  }

  Map<String, String> seal(String plaintext) {
    final nonce = Uint8List(12);
    final rnd = Random.secure();
    for (var i = 0; i < nonce.length; i++) {
      nonce[i] = rnd.nextInt(256);
    }
    final cipher = GCMBlockCipher(AESEngine())
      ..init(
        true,
        AEADParameters(KeyParameter(_key), 128, nonce, Uint8List(0)),
      );
    final input = Uint8List.fromList(utf8.encode(plaintext));
    final out = cipher.process(input);
    return {
      'nonce': base64Encode(nonce),
      'ct': base64Encode(out),
    };
  }

  String? open(Map<String, dynamic> sealed) {
    try {
      final nonce = base64Decode(sealed['nonce'] as String);
      final ct = base64Decode(sealed['ct'] as String);
      final cipher = GCMBlockCipher(AESEngine())
        ..init(
          false,
          AEADParameters(KeyParameter(_key), 128, nonce, Uint8List(0)),
        );
      final plain = cipher.process(ct);
      return utf8.decode(plain);
    } catch (_) {
      return null;
    }
  }
}

/// AES-GCM for media ciphertext before upload. Key travels inside the chat envelope.
class MediaSeal {
  static ({Uint8List ciphertext, String keyB64, String nonceB64}) seal(
    Uint8List plaintext,
  ) {
    final key = Uint8List(32);
    final nonce = Uint8List(12);
    final rnd = Random.secure();
    for (var i = 0; i < key.length; i++) {
      key[i] = rnd.nextInt(256);
    }
    for (var i = 0; i < nonce.length; i++) {
      nonce[i] = rnd.nextInt(256);
    }
    final cipher = GCMBlockCipher(AESEngine())
      ..init(true, AEADParameters(KeyParameter(key), 128, nonce, Uint8List(0)));
    final out = cipher.process(plaintext);
    return (
      ciphertext: out,
      keyB64: base64Encode(key),
      nonceB64: base64Encode(nonce),
    );
  }

  static Uint8List? open(Uint8List ciphertext, String keyB64, String nonceB64) {
    try {
      final key = base64Decode(keyB64);
      final nonce = base64Decode(nonceB64);
      final cipher = GCMBlockCipher(AESEngine())
        ..init(
          false,
          AEADParameters(KeyParameter(key), 128, nonce, Uint8List(0)),
        );
      return cipher.process(ciphertext);
    } catch (_) {
      return null;
    }
  }
}

/// Passphrase-wrapped AES-GCM for encrypted backup blobs (PBKDF2-HMAC-SHA256).
class PassphraseSeal {
  static const _iterations = 120000;

  static Uint8List _deriveKey(String passphrase, Uint8List salt) {
    final deriv = PBKDF2KeyDerivator(HMac(SHA256Digest(), 64))
      ..init(Pbkdf2Parameters(salt, _iterations, 32));
    return deriv.process(Uint8List.fromList(utf8.encode(passphrase)));
  }

  static Map<String, String> seal(String passphrase, String plaintext) {
    final salt = Uint8List(16);
    final nonce = Uint8List(12);
    final rnd = Random.secure();
    for (var i = 0; i < salt.length; i++) {
      salt[i] = rnd.nextInt(256);
    }
    for (var i = 0; i < nonce.length; i++) {
      nonce[i] = rnd.nextInt(256);
    }
    final key = _deriveKey(passphrase, salt);
    final cipher = GCMBlockCipher(AESEngine())
      ..init(true, AEADParameters(KeyParameter(key), 128, nonce, Uint8List(0)));
    final out = cipher.process(Uint8List.fromList(utf8.encode(plaintext)));
    return {
      'v': '1',
      'kdf': 'pbkdf2-sha256',
      'iter': '$_iterations',
      'salt': base64Encode(salt),
      'nonce': base64Encode(nonce),
      'ct': base64Encode(out),
    };
  }

  static String? open(String passphrase, Map<String, dynamic> sealed) {
    try {
      final salt = base64Decode(sealed['salt'] as String);
      final nonce = base64Decode(sealed['nonce'] as String);
      final ct = base64Decode(sealed['ct'] as String);
      final iter = int.tryParse('${sealed['iter']}') ?? _iterations;
      final deriv = PBKDF2KeyDerivator(HMac(SHA256Digest(), 64))
        ..init(Pbkdf2Parameters(salt, iter, 32));
      final key = deriv.process(Uint8List.fromList(utf8.encode(passphrase)));
      final cipher = GCMBlockCipher(AESEngine())
        ..init(
          false,
          AEADParameters(KeyParameter(key), 128, nonce, Uint8List(0)),
        );
      return utf8.decode(cipher.process(ct));
    } catch (_) {
      return null;
    }
  }
}

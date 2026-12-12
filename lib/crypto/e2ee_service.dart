import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Base64-encoded AES-256-GCM ciphertext (including 16-byte auth tag) and nonce.
class EncryptedPayload {
  const EncryptedPayload({
    required this.ciphertextBase64,
    required this.nonceBase64,
  });

  final String ciphertextBase64;
  final String nonceBase64;
}

/// Cryptographic identity holding an in-memory X25519 key pair.
///
/// The private key bytes must stay strictly in volatile memory and never be
/// written unencrypted to persistent browser or device storage.
class E2eeIdentity {
  const E2eeIdentity({
    required this.keyPair,
    required this.publicKeyBase64,
  });

  final SimpleKeyPairData keyPair;
  final String publicKeyBase64;

  List<int> get privateKeyBytes => keyPair.bytes;
}

/// Standard E2EE message encryption engine using X25519 + HKDF-SHA256 + AES-256-GCM.
class E2eeService {
  E2eeService({
    X25519? x25519,
    AesGcm? aesGcm,
    Hkdf? hkdf,
  })  : _x25519 = x25519 ?? X25519(),
        _aesGcm = aesGcm ?? AesGcm.with256bits(),
        _hkdf = hkdf ?? Hkdf(hmac: Hmac.sha256(), outputLength: 32);

  static final List<int> _kdfInfo = utf8.encode('loftpost-e2ee-msg-v1');
  static const int _gcmNonceLength = 12;
  static const int _gcmMacLength = 16;

  final X25519 _x25519;
  final AesGcm _aesGcm;
  final Hkdf _hkdf;

  /// Generates a fresh random 32-byte X25519 identity key pair.
  Future<E2eeIdentity> generateIdentity() async {
    final seed = randomBytes(32);
    return identityFromSeed(seed);
  }

  /// Reconstructs an X25519 identity key pair from a 32-byte private seed.
  Future<E2eeIdentity> identityFromSeed(List<int> seedBytes) async {
    if (seedBytes.length != 32) {
      throw ArgumentError.value(
        seedBytes.length,
        'seedBytes',
        'X25519 private seed must be exactly 32 bytes',
      );
    }
    final keyPair = await _x25519.newKeyPairFromSeed(seedBytes);
    final extracted = await keyPair.extract();
    final publicKey = await extracted.extractPublicKey();
    return E2eeIdentity(
      keyPair: extracted,
      publicKeyBase64: base64Encode(publicKey.bytes),
    );
  }

  /// Derives a 256-bit AES-GCM shared key via X25519 ECDH + HKDF-SHA256.
  Future<SecretKey> deriveConversationKey({
    required SimpleKeyPair myKeyPair,
    required String peerPublicKeyBase64,
  }) async {
    final peerBytes = base64Decode(peerPublicKeyBase64.trim());
    if (peerBytes.length != 32) {
      throw ArgumentError.value(
        peerBytes.length,
        'peerPublicKeyBase64',
        'X25519 public key must be 32 bytes',
      );
    }
    final peerPublicKey = SimplePublicKey(peerBytes, type: KeyPairType.x25519);
    final dhSecret = await _x25519.sharedSecretKey(
      keyPair: myKeyPair,
      remotePublicKey: peerPublicKey,
    );
    return _hkdf.deriveKey(
      secretKey: dhSecret,
      info: _kdfInfo,
    );
  }

  /// Encrypts [plaintext] for [peerPublicKeyBase64] with a fresh 96-bit nonce.
  Future<EncryptedPayload> encryptMessage({
    required String plaintext,
    required SimpleKeyPair myKeyPair,
    required String peerPublicKeyBase64,
    List<int> aad = const <int>[],
  }) async {
    final sharedKey = await deriveConversationKey(
      myKeyPair: myKeyPair,
      peerPublicKeyBase64: peerPublicKeyBase64,
    );
    final nonce = randomBytes(_gcmNonceLength);
    final secretBox = await _aesGcm.encrypt(
      utf8.encode(plaintext),
      secretKey: sharedKey,
      nonce: nonce,
      aad: aad,
    );
    // Pack ciphertext + 16-byte GCM authentication tag into `ciphertext`.
    final combined = Uint8List.fromList([
      ...secretBox.cipherText,
      ...secretBox.mac.bytes,
    ]);
    return EncryptedPayload(
      ciphertextBase64: base64Encode(combined),
      nonceBase64: base64Encode(secretBox.nonce),
    );
  }

  /// Decrypts [payload] received from [peerPublicKeyBase64].
  ///
  /// Throws [SecretBoxAuthenticationError] if authentication fails.
  Future<String> decryptMessage({
    required EncryptedPayload payload,
    required SimpleKeyPair myKeyPair,
    required String peerPublicKeyBase64,
    List<int> aad = const <int>[],
  }) async {
    final sharedKey = await deriveConversationKey(
      myKeyPair: myKeyPair,
      peerPublicKeyBase64: peerPublicKeyBase64,
    );
    final nonce = base64Decode(payload.nonceBase64.trim());
    final combined = base64Decode(payload.ciphertextBase64.trim());
    if (nonce.length != _gcmNonceLength || combined.length < _gcmMacLength) {
      throw const FormatException('Malformed encrypted message payload');
    }
    final cipherLen = combined.length - _gcmMacLength;
    final secretBox = SecretBox(
      combined.sublist(0, cipherLen),
      nonce: nonce,
      mac: Mac(combined.sublist(cipherLen)),
    );
    final clearBytes = await _aesGcm.decrypt(
      secretBox,
      secretKey: sharedKey,
      aad: aad,
    );
    return utf8.decode(clearBytes);
  }

  /// Generates cryptographically secure random bytes.
  static Uint8List randomBytes(int length) {
    final rng = Random.secure();
    return Uint8List.fromList(
      List<int>.generate(length, (_) => rng.nextInt(256)),
    );
  }
}

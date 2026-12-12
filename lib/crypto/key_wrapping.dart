import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'e2ee_service.dart';

/// Backup record ready to persist in Supabase `key_backups`.
class WrappedKeyBackup {
  const WrappedKeyBackup({
    required this.unlockType,
    this.credentialId,
    required this.saltBase64,
    required this.wrappedPrivateKeyBase64,
  });

  final String unlockType; // 'passkey_prf' | 'passphrase'
  final String? credentialId;
  final String saltBase64;
  final String wrappedPrivateKeyBase64;
}

/// Wraps and unwraps the 32-byte X25519 private key seed using a user-chosen
/// recovery passphrase stretched via Argon2id + AES-256-GCM.
class PassphraseKeyWrapper {
  PassphraseKeyWrapper({
    Argon2id? argon2id,
    AesGcm? aesGcm,
  })  : _argon2id = argon2id ??
            Argon2id(
              memory: 19456, // ~19 MiB OWASP browser-safe baseline
              iterations: 2,
              parallelism: 1,
              hashLength: 32,
            ),
        _aesGcm = aesGcm ?? AesGcm.with256bits();

  static const int _saltLength = 16;
  static const int _nonceLength = 12;
  static const int _macLength = 16;
  static final List<int> _aad = utf8.encode('loftpost-key-backup:passphrase:v1');

  final Argon2id _argon2id;
  final AesGcm _aesGcm;

  Future<WrappedKeyBackup> wrapPrivateKey({
    required List<int> privateKeyBytes,
    required String passphrase,
  }) async {
    if (privateKeyBytes.length != 32) {
      throw ArgumentError('Private key seed must be 32 bytes');
    }
    if (passphrase.isEmpty) {
      throw ArgumentError('Passphrase must not be empty');
    }

    final salt = E2eeService.randomBytes(_saltLength);
    final kek = await _argon2id.deriveKeyFromPassword(
      password: passphrase,
      nonce: salt,
    );
    final nonce = E2eeService.randomBytes(_nonceLength);
    final secretBox = await _aesGcm.encrypt(
      privateKeyBytes,
      secretKey: kek,
      nonce: nonce,
      aad: _aad,
    );

    return WrappedKeyBackup(
      unlockType: 'passphrase',
      saltBase64: base64Encode(salt),
      wrappedPrivateKeyBase64: base64Encode(
        secretBox.concatenation(nonce: true, mac: true),
      ),
    );
  }

  Future<Uint8List> unwrapPrivateKey({
    required String wrappedPrivateKeyBase64,
    required String saltBase64,
    required String passphrase,
  }) async {
    final salt = base64Decode(saltBase64.trim());
    final blob = base64Decode(wrappedPrivateKeyBase64.trim());
    final kek = await _argon2id.deriveKeyFromPassword(
      password: passphrase,
      nonce: salt,
    );
    final secretBox = SecretBox.fromConcatenation(
      blob,
      nonceLength: _nonceLength,
      macLength: _macLength,
    );
    final clear = await _aesGcm.decrypt(
      secretBox,
      secretKey: kek,
      aad: _aad,
    );
    return Uint8List.fromList(clear);
  }
}

/// Wraps and unwraps the 32-byte X25519 private key seed using the 32-byte
/// output of the WebAuthn PRF extension stretched via HKDF-SHA256 + AES-256-GCM.
class PrfKeyWrapper {
  PrfKeyWrapper({
    Hkdf? hkdf,
    AesGcm? aesGcm,
  })  : _hkdf = hkdf ?? Hkdf(hmac: Hmac.sha256(), outputLength: 32),
        _aesGcm = aesGcm ?? AesGcm.with256bits();

  static const int _nonceLength = 12;
  static const int _macLength = 16;
  static final List<int> _hkdfInfo = utf8.encode('loftpost-webauthn-prf-kek-v1');
  static final List<int> _aad = utf8.encode('loftpost-key-backup:passkey_prf:v1');

  final Hkdf _hkdf;
  final AesGcm _aesGcm;

  Future<SecretKey> _deriveKek({
    required List<int> prfOutput,
    required List<int> salt,
  }) async {
    if (prfOutput.length < 32) {
      throw ArgumentError('WebAuthn PRF output must be at least 32 bytes');
    }
    return _hkdf.deriveKey(
      secretKey: SecretKey(prfOutput),
      nonce: salt,
      info: _hkdfInfo,
    );
  }

  Future<WrappedKeyBackup> wrapPrivateKey({
    required List<int> privateKeyBytes,
    required List<int> prfOutput,
    required List<int> prfSalt,
    required String credentialId,
  }) async {
    if (privateKeyBytes.length != 32) {
      throw ArgumentError('Private key seed must be 32 bytes');
    }
    final kek = await _deriveKek(prfOutput: prfOutput, salt: prfSalt);
    final nonce = E2eeService.randomBytes(_nonceLength);
    final secretBox = await _aesGcm.encrypt(
      privateKeyBytes,
      secretKey: kek,
      nonce: nonce,
      aad: _aad,
    );

    return WrappedKeyBackup(
      unlockType: 'passkey_prf',
      credentialId: credentialId,
      saltBase64: base64Encode(prfSalt),
      wrappedPrivateKeyBase64: base64Encode(
        secretBox.concatenation(nonce: true, mac: true),
      ),
    );
  }

  Future<Uint8List> unwrapPrivateKey({
    required String wrappedPrivateKeyBase64,
    required String saltBase64,
    required List<int> prfOutput,
  }) async {
    final salt = base64Decode(saltBase64.trim());
    final blob = base64Decode(wrappedPrivateKeyBase64.trim());
    final kek = await _deriveKek(prfOutput: prfOutput, salt: salt);
    final secretBox = SecretBox.fromConcatenation(
      blob,
      nonceLength: _nonceLength,
      macLength: _macLength,
    );
    final clear = await _aesGcm.decrypt(
      secretBox,
      secretKey: kek,
      aad: _aad,
    );
    return Uint8List.fromList(clear);
  }
}

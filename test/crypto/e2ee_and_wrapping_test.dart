import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loftpost/crypto/e2ee_service.dart';
import 'package:loftpost/crypto/key_wrapping.dart';

void main() {
  group('E2eeService (X25519 + HKDF-SHA256 + AES-256-GCM)', () {
    final e2ee = E2eeService();

    test('encrypts and decrypts message round-trip between two identities', () async {
      final alice = await e2ee.generateIdentity();
      final bob = await e2ee.generateIdentity();

      const secretMessage = 'Carry this note over the Alps at 80 km/h!';
      final encrypted = await e2ee.encryptMessage(
        plaintext: secretMessage,
        myKeyPair: alice.keyPair,
        peerPublicKeyBase64: bob.publicKeyBase64,
      );

      expect(encrypted.ciphertextBase64, isNotEmpty);
      expect(encrypted.nonceBase64, isNotEmpty);
      expect(
        utf8.decode(base64Decode(encrypted.nonceBase64).length == 12
            ? [111, 107]
            : [110, 111]),
        'ok',
      );

      final decryptedByBob = await e2ee.decryptMessage(
        payload: encrypted,
        myKeyPair: bob.keyPair,
        peerPublicKeyBase64: alice.publicKeyBase64,
      );
      expect(decryptedByBob, secretMessage);

      // Sender can also decrypt their own sent message using recipient public key.
      final decryptedByAlice = await e2ee.decryptMessage(
        payload: encrypted,
        myKeyPair: alice.keyPair,
        peerPublicKeyBase64: bob.publicKeyBase64,
      );
      expect(decryptedByAlice, secretMessage);
    });

    test('rejects tampered ciphertext or wrong recipient key', () async {
      final alice = await e2ee.generateIdentity();
      final bob = await e2ee.generateIdentity();
      final eve = await e2ee.generateIdentity();

      final encrypted = await e2ee.encryptMessage(
        plaintext: 'Top secret loft coordinates',
        myKeyPair: alice.keyPair,
        peerPublicKeyBase64: bob.publicKeyBase64,
      );

      // Tamper 1 bit in ciphertext
      final bytes = base64Decode(encrypted.ciphertextBase64);
      bytes[0] ^= 0x01;
      final tampered = EncryptedPayload(
        ciphertextBase64: base64Encode(bytes),
        nonceBase64: encrypted.nonceBase64,
      );

      await expectLater(
        e2ee.decryptMessage(
          payload: tampered,
          myKeyPair: bob.keyPair,
          peerPublicKeyBase64: alice.publicKeyBase64,
        ),
        throwsA(isA<SecretBoxAuthenticationError>()),
      );

      // Wrong key (Eve) cannot decrypt
      await expectLater(
        e2ee.decryptMessage(
          payload: encrypted,
          myKeyPair: eve.keyPair,
          peerPublicKeyBase64: alice.publicKeyBase64,
        ),
        throwsA(isA<SecretBoxAuthenticationError>()),
      );
    });

    test('rejects tampered nonce and never reuses nonces across encryptions', () async {
      final alice = await e2ee.generateIdentity();
      final bob = await e2ee.generateIdentity();

      final first = await e2ee.encryptMessage(
        plaintext: 'Identical message',
        myKeyPair: alice.keyPair,
        peerPublicKeyBase64: bob.publicKeyBase64,
      );
      final second = await e2ee.encryptMessage(
        plaintext: 'Identical message',
        myKeyPair: alice.keyPair,
        peerPublicKeyBase64: bob.publicKeyBase64,
      );

      expect(first.nonceBase64, isNot(second.nonceBase64));
      expect(first.ciphertextBase64, isNot(second.ciphertextBase64));

      final nonceBytes = base64Decode(first.nonceBase64);
      nonceBytes[0] ^= 0x01;
      final tamperedNoncePayload = EncryptedPayload(
        ciphertextBase64: first.ciphertextBase64,
        nonceBase64: base64Encode(nonceBytes),
      );

      await expectLater(
        e2ee.decryptMessage(
          payload: tamperedNoncePayload,
          myKeyPair: bob.keyPair,
          peerPublicKeyBase64: alice.publicKeyBase64,
        ),
        throwsA(isA<SecretBoxAuthenticationError>()),
      );
    });
  });

  group('Two-layer Key Wrapping (Argon2id + WebAuthn PRF HKDF)', () {
    final e2ee = E2eeService();
    // Use lightweight Argon2id parameters in unit tests for fast execution;
    // production default uses 19 MiB (19456 KiB), 2 iterations.
    final fastArgon2id = Argon2id(
      memory: 1024,
      iterations: 1,
      parallelism: 1,
      hashLength: 32,
    );

    test('PassphraseKeyWrapper wraps and unwraps identical X25519 identity', () async {
      final identity = await e2ee.generateIdentity();
      final wrapper = PassphraseKeyWrapper(argon2id: fastArgon2id);

      final backup = await wrapper.wrapPrivateKey(
        privateKeyBytes: identity.privateKeyBytes,
        passphrase: 'correct-horse-pigeon-loft',
      );
      expect(backup.unlockType, 'passphrase');
      expect(backup.credentialId, isNull);

      final recoveredSeed = await wrapper.unwrapPrivateKey(
        wrappedPrivateKeyBase64: backup.wrappedPrivateKeyBase64,
        saltBase64: backup.saltBase64,
        passphrase: 'correct-horse-pigeon-loft',
      );
      final recoveredIdentity = await e2ee.identityFromSeed(recoveredSeed);

      expect(recoveredIdentity.publicKeyBase64, identity.publicKeyBase64);
      expect(recoveredIdentity.privateKeyBytes, identity.privateKeyBytes);

      await expectLater(
        wrapper.unwrapPrivateKey(
          wrappedPrivateKeyBase64: backup.wrappedPrivateKeyBase64,
          saltBase64: backup.saltBase64,
          passphrase: 'wrong-passphrase',
        ),
        throwsA(isA<SecretBoxAuthenticationError>()),
      );
    });

    test('PrfKeyWrapper and PassphraseKeyWrapper recover the exact same X25519 seed', () async {
      final identity = await e2ee.generateIdentity();
      final passWrapper = PassphraseKeyWrapper(argon2id: fastArgon2id);
      final prfWrapper = PrfKeyWrapper();

      final prfOutput = Uint8List.fromList(List<int>.generate(32, (i) => i + 10));
      final prfSalt = Uint8List.fromList(List<int>.generate(32, (i) => 255 - i));

      final passBackup = await passWrapper.wrapPrivateKey(
        privateKeyBytes: identity.privateKeyBytes,
        passphrase: 'backup-passphrase-123',
      );
      final prfBackup = await prfWrapper.wrapPrivateKey(
        privateKeyBytes: identity.privateKeyBytes,
        prfOutput: prfOutput,
        prfSalt: prfSalt,
        credentialId: 'cred-abc-123',
      );
      expect(prfBackup.unlockType, 'passkey_prf');
      expect(prfBackup.credentialId, 'cred-abc-123');

      final seedFromPrf = await prfWrapper.unwrapPrivateKey(
        wrappedPrivateKeyBase64: prfBackup.wrappedPrivateKeyBase64,
        saltBase64: prfBackup.saltBase64,
        prfOutput: prfOutput,
      );
      final seedFromPass = await passWrapper.unwrapPrivateKey(
        wrappedPrivateKeyBase64: passBackup.wrappedPrivateKeyBase64,
        saltBase64: passBackup.saltBase64,
        passphrase: 'backup-passphrase-123',
      );

      expect(seedFromPrf, identity.privateKeyBytes);
      expect(seedFromPass, identity.privateKeyBytes);

      final wrongPrf = Uint8List.fromList(List<int>.filled(32, 0));
      await expectLater(
        prfWrapper.unwrapPrivateKey(
          wrappedPrivateKeyBase64: prfBackup.wrappedPrivateKeyBase64,
          saltBase64: prfBackup.saltBase64,
          prfOutput: wrongPrf,
        ),
        throwsA(isA<SecretBoxAuthenticationError>()),
      );
    });

    test('rejects tampered wrapped key and wrong PRF salt', () async {
      final identity = await e2ee.generateIdentity();
      final passWrapper = PassphraseKeyWrapper(argon2id: fastArgon2id);
      final prfWrapper = PrfKeyWrapper();

      final passBackup = await passWrapper.wrapPrivateKey(
        privateKeyBytes: identity.privateKeyBytes,
        passphrase: 'strong-passphrase',
      );
      final tamperedBytes = base64Decode(passBackup.wrappedPrivateKeyBase64);
      tamperedBytes[0] ^= 0x01;

      await expectLater(
        passWrapper.unwrapPrivateKey(
          wrappedPrivateKeyBase64: base64Encode(tamperedBytes),
          saltBase64: passBackup.saltBase64,
          passphrase: 'strong-passphrase',
        ),
        throwsA(isA<SecretBoxAuthenticationError>()),
      );

      final prfOutput = Uint8List.fromList(List<int>.generate(32, (i) => i + 1));
      final prfSalt = Uint8List.fromList(List<int>.generate(32, (i) => i + 2));
      final prfBackup = await prfWrapper.wrapPrivateKey(
        privateKeyBytes: identity.privateKeyBytes,
        prfOutput: prfOutput,
        prfSalt: prfSalt,
        credentialId: 'cred-salt-test',
      );

      final wrongSalt = Uint8List.fromList(List<int>.filled(32, 9));
      await expectLater(
        prfWrapper.unwrapPrivateKey(
          wrappedPrivateKeyBase64: prfBackup.wrappedPrivateKeyBase64,
          saltBase64: base64Encode(wrongSalt),
          prfOutput: prfOutput,
        ),
        throwsA(isA<SecretBoxAuthenticationError>()),
      );
    });
  });
}

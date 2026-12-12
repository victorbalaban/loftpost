import 'dart:typed_data';

import 'webauthn_prf.dart';

WebAuthnPrfClient createPlatformWebAuthnPrfClient() => _StubWebAuthnPrfClient();

class _StubWebAuthnPrfClient implements WebAuthnPrfClient {
  @override
  bool get isSupported => false;

  @override
  Future<PasskeyPrfRegistration> registerAndEvaluatePrf({
    required String userId,
    required String username,
    required String displayName,
  }) async {
    throw UnsupportedError(
      'WebAuthn PRF is only available in browser PWA contexts.',
    );
  }

  @override
  Future<Uint8List> evaluatePrf({
    required String credentialIdBase64Url,
    required Uint8List prfSalt,
  }) async {
    throw UnsupportedError(
      'WebAuthn PRF is only available in browser PWA contexts.',
    );
  }
}

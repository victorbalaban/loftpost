import 'dart:typed_data';

import 'webauthn_prf_stub.dart'
    if (dart.library.js_interop) 'webauthn_prf_web.dart' as impl;

/// Outcome of registering a Passkey with the WebAuthn PRF extension.
class PasskeyPrfRegistration {
  const PasskeyPrfRegistration({
    required this.credentialIdBase64Url,
    required this.prfEnabled,
    required this.prfSalt,
    this.prfOutput,
  });

  final String credentialIdBase64Url;
  final bool prfEnabled;
  final Uint8List prfSalt;
  final Uint8List? prfOutput;
}

/// Platform-independent interface for WebAuthn PRF biometric key wrapping.
abstract class WebAuthnPrfClient {
  /// Returns `true` when running in a secure browser context with WebAuthn.
  bool get isSupported;

  /// Registers a Passkey and evaluates the WebAuthn PRF extension with a fresh
  /// 32-byte salt. If the authenticator sets `prf.enabled = true` without
  /// returning `prf.results.first` during creation, immediately performs an
  /// assertion (`credentials.get`) with the same credential & salt.
  Future<PasskeyPrfRegistration> registerAndEvaluatePrf({
    required String userId,
    required String username,
    required String displayName,
  });

  /// Prompts the user to authenticate with an existing Passkey and evaluates
  /// the PRF extension using [prfSalt] to recover the 32-byte PRF secret.
  Future<Uint8List> evaluatePrf({
    required String credentialIdBase64Url,
    required Uint8List prfSalt,
  });
}

WebAuthnPrfClient createWebAuthnPrfClient() => impl.createPlatformWebAuthnPrfClient();

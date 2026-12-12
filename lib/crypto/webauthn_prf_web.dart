import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'e2ee_service.dart';
import 'webauthn_prf.dart';

WebAuthnPrfClient createPlatformWebAuthnPrfClient() => BrowserWebAuthnPrfClient();

class BrowserWebAuthnPrfClient implements WebAuthnPrfClient {
  @override
  bool get isSupported {
    if (!web.window.isSecureContext) return false;
    final hasCredentials =
        web.window.navigator.hasProperty('credentials'.toJS).toDart;
    final hasPublicKeyCredential =
        globalContext.hasProperty('PublicKeyCredential'.toJS).toDart;
    return hasCredentials && hasPublicKeyCredential;
  }

  @override
  Future<PasskeyPrfRegistration> registerAndEvaluatePrf({
    required String userId,
    required String username,
    required String displayName,
  }) async {
    if (!isSupported) {
      throw UnsupportedError(
        'WebAuthn requires HTTPS (or localhost) in a supported browser.',
      );
    }

    final challenge = E2eeService.randomBytes(32);
    final prfSalt = E2eeService.randomBytes(32);
    final userIdBytes = Uint8List.fromList(utf8.encode(userId));
    final rpId = web.window.location.hostname;

    final publicKey = JSObject()
      ..['challenge'] = challenge.toJS
      ..['rp'] = (JSObject()
        ..['name'] = 'Loftpost'.toJS
        ..['id'] = rpId.toJS)
      ..['user'] = (JSObject()
        ..['id'] = userIdBytes.toJS
        ..['name'] = username.toJS
        ..['displayName'] = displayName.toJS)
      ..['pubKeyCredParams'] = <JSObject>[
        JSObject()
          ..['type'] = 'public-key'.toJS
          ..['alg'] = (-7).toJS, // ES256
        JSObject()
          ..['type'] = 'public-key'.toJS
          ..['alg'] = (-257).toJS, // RS256
      ].toJS
      ..['authenticatorSelection'] = (JSObject()
        ..['residentKey'] = 'preferred'.toJS
        ..['userVerification'] = 'required'.toJS)
      ..['timeout'] = 60000.toJS
      ..['attestation'] = 'none'.toJS
      ..['extensions'] = (JSObject()
        ..['prf'] = (JSObject()
          ..['eval'] = (JSObject()..['first'] = prfSalt.toJS)));

    final options = JSObject()..['publicKey'] = publicKey;
    final credentialsContainer =
        web.window.navigator.getProperty<JSObject>('credentials'.toJS);
    final promise =
        credentialsContainer.callMethod<JSPromise<JSAny?>>('create'.toJS, options);
    final credAny = await promise.toDart;
    if (credAny == null) {
      throw StateError('Passkey registration was cancelled.');
    }

    final cred = credAny as JSObject;
    final rawId = _bufferToBytes(cred.getProperty<JSAny?>('rawId'.toJS));
    if (rawId == null) {
      throw StateError('Credential did not return rawId.');
    }
    final credentialId = _base64UrlEncodeNoPad(rawId);

    final extResults =
        cred.callMethod<JSObject?>('getClientExtensionResults'.toJS);
    final prfResult = extResults?.getProperty<JSObject?>('prf'.toJS);
    final prfEnabled =
        prfResult?.getProperty<JSBoolean?>('enabled'.toJS)?.toDart ?? false;

    if (!prfEnabled) {
      return PasskeyPrfRegistration(
        credentialIdBase64Url: credentialId,
        prfEnabled: false,
        prfSalt: prfSalt,
      );
    }

    var prfOutput = _extractPrfFirst(prfResult);
    // Many authenticators report `prf.enabled: true` on `create()` without
    // returning `results.first` until an explicit `get()` assertion.
    prfOutput ??= await evaluatePrf(
      credentialIdBase64Url: credentialId,
      prfSalt: prfSalt,
    );

    return PasskeyPrfRegistration(
      credentialIdBase64Url: credentialId,
      prfEnabled: true,
      prfSalt: prfSalt,
      prfOutput: prfOutput,
    );
  }

  @override
  Future<Uint8List> evaluatePrf({
    required String credentialIdBase64Url,
    required Uint8List prfSalt,
  }) async {
    if (!isSupported) {
      throw UnsupportedError('WebAuthn is not supported in this context.');
    }

    final challenge = E2eeService.randomBytes(32);
    final credIdBytes = _base64UrlDecode(credentialIdBase64Url);
    final rpId = web.window.location.hostname;

    final publicKey = JSObject()
      ..['challenge'] = challenge.toJS
      ..['rpId'] = rpId.toJS
      ..['allowCredentials'] = <JSObject>[
        JSObject()
          ..['type'] = 'public-key'.toJS
          ..['id'] = credIdBytes.toJS,
      ].toJS
      ..['userVerification'] = 'required'.toJS
      ..['timeout'] = 60000.toJS
      ..['extensions'] = (JSObject()
        ..['prf'] = (JSObject()
          ..['eval'] = (JSObject()..['first'] = prfSalt.toJS)));

    final options = JSObject()..['publicKey'] = publicKey;
    final credentialsContainer =
        web.window.navigator.getProperty<JSObject>('credentials'.toJS);
    final promise =
        credentialsContainer.callMethod<JSPromise<JSAny?>>('get'.toJS, options);
    final assertionAny = await promise.toDart;
    if (assertionAny == null) {
      throw StateError('Passkey authentication was cancelled.');
    }

    final assertion = assertionAny as JSObject;
    final extResults =
        assertion.callMethod<JSObject?>('getClientExtensionResults'.toJS);
    final prfResult = extResults?.getProperty<JSObject?>('prf'.toJS);
    final prfOutput = _extractPrfFirst(prfResult);
    if (prfOutput == null || prfOutput.length < 32) {
      throw StateError(
        'This Passkey or browser did not return WebAuthn PRF key material. '
        'Use your recovery passphrase instead.',
      );
    }
    return prfOutput;
  }

  Uint8List? _extractPrfFirst(JSObject? prfResult) {
    if (prfResult == null) return null;
    final results = prfResult.getProperty<JSObject?>('results'.toJS);
    if (results == null) return null;
    return _bufferToBytes(results.getProperty<JSAny?>('first'.toJS));
  }

  Uint8List? _bufferToBytes(JSAny? value) {
    if (value == null) return null;
    if (value.isA<JSArrayBuffer>()) {
      return (value as JSArrayBuffer).toDart.asUint8List();
    }
    if (value.isA<JSUint8Array>()) {
      return (value as JSUint8Array).toDart;
    }
    return null;
  }

  static String _base64UrlEncodeNoPad(Uint8List bytes) =>
      base64UrlEncode(bytes).replaceAll('=', '');

  static Uint8List _base64UrlDecode(String input) {
    final normalized = base64Url.normalize(input.trim());
    return Uint8List.fromList(base64Decode(normalized));
  }
}

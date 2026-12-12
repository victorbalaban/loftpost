import 'web_push_client.dart';

WebPushClient createPlatformWebPushClient() => _StubWebPushClient();

class _StubWebPushClient implements WebPushClient {
  @override
  Future<PushEnvStatus> inspectEnvironment() async {
    return const PushEnvStatus(
      isPushSupported: false,
      isIosSafariNonStandalone: false,
      isStandalone: false,
      permission: PushPermissionState.unsupported,
    );
  }

  @override
  Future<BrowserPushSubscription> subscribe(
    String vapidPublicKeyBase64Url,
  ) async {
    throw UnsupportedError('Web Push is only available in browser PWAs.');
  }

  @override
  Future<String?> unsubscribeAndGetEndpoint() async => null;
}

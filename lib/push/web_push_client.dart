import 'web_push_client_stub.dart'
    if (dart.library.js_interop) 'web_push_client_web.dart' as impl;

enum PushPermissionState {
  unsupported,
  promptNeeded,
  granted,
  denied,
}

class PushEnvStatus {
  const PushEnvStatus({
    required this.isPushSupported,
    required this.isIosSafariNonStandalone,
    required this.isStandalone,
    required this.permission,
  });

  final bool isPushSupported;
  final bool isIosSafariNonStandalone;
  final bool isStandalone;
  final PushPermissionState permission;
}

class BrowserPushSubscription {
  const BrowserPushSubscription({
    required this.endpoint,
    required this.p256dh,
    required this.authSecret,
  });

  final String endpoint;
  final String p256dh;
  final String authSecret;
}

abstract class WebPushClient {
  Future<PushEnvStatus> inspectEnvironment();

  /// Must be invoked directly from a user tap (required by iOS Safari).
  Future<BrowserPushSubscription> subscribe(String vapidPublicKeyBase64Url);

  Future<String?> unsubscribeAndGetEndpoint();
}

WebPushClient createWebPushClient() => impl.createPlatformWebPushClient();

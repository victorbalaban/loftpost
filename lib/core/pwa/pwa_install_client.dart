import 'pwa_install_client_stub.dart'
    if (dart.library.js_interop) 'pwa_install_client_web.dart';

/// Platform abstraction for detecting non-standalone Android browsers and
/// triggering the native `beforeinstallprompt` PWA install flow when available.
abstract class PwaInstallClient {
  bool get isAndroidNonStandalone;

  bool get canPromptInstall;

  void initialize({required void Function() onStateChanged});

  /// Triggers the browser's native install prompt if available.
  /// Returns `true` if the user accepted the install prompt.
  Future<bool> promptInstall();

  void dispose();
}

PwaInstallClient createPwaInstallClient() => createPlatformPwaInstallClient();

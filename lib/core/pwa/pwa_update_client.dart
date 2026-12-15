import 'pwa_update_client_stub.dart'
    if (dart.library.js_interop) 'pwa_update_client_web.dart';

/// Platform abstraction for detecting Service Worker updates and reloading the PWA.
abstract class PwaUpdateClient {
  bool get isUpdateAvailable;

  void initialize({required void Function() onUpdateAvailable});

  void reloadApp();

  void dispose();
}

PwaUpdateClient createPwaUpdateClient() => createPlatformPwaUpdateClient();

import 'pwa_update_client.dart';

PwaUpdateClient createPlatformPwaUpdateClient() => _StubPwaUpdateClient();

class _StubPwaUpdateClient implements PwaUpdateClient {
  @override
  bool get isUpdateAvailable => false;

  @override
  void initialize({required void Function() onUpdateAvailable}) {}

  @override
  void reloadApp() {}

  @override
  void dispose() {}
}

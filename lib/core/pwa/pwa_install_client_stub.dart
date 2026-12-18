import 'pwa_install_client.dart';

PwaInstallClient createPlatformPwaInstallClient() => _StubPwaInstallClient();

class _StubPwaInstallClient implements PwaInstallClient {
  @override
  bool get isAndroidNonStandalone => false;

  @override
  bool get canPromptInstall => false;

  @override
  void initialize({required void Function() onStateChanged}) {}

  @override
  Future<bool> promptInstall() async => false;

  @override
  void dispose() {}
}

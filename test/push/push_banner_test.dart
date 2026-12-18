import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loftpost/core/pwa/pwa_install_client.dart';
import 'package:loftpost/push/android_install_banner.dart';
import 'package:loftpost/push/ios_install_banner.dart';
import 'package:loftpost/push/push_controller.dart';
import 'package:loftpost/push/web_push_client.dart';

class _FakeWebPushClient implements WebPushClient {
  _FakeWebPushClient(this._status);
  final PushEnvStatus _status;

  @override
  Future<PushEnvStatus> inspectEnvironment() async => _status;

  @override
  Future<BrowserPushSubscription> subscribe(String vapidPublicKeyBase64Url) {
    throw UnimplementedError();
  }

  @override
  Future<String?> unsubscribeAndGetEndpoint() async => null;
}

class _FakePwaInstallClient implements PwaInstallClient {
  _FakePwaInstallClient({
    required bool isAndroidNonStandalone,
    required bool canPromptInstall,
  })  : _isAndroidNonStandalone = isAndroidNonStandalone,
        _canPromptInstall = canPromptInstall;

  bool _isAndroidNonStandalone;
  bool _canPromptInstall;
  int promptCallCount = 0;
  void Function()? _onStateChanged;

  @override
  bool get isAndroidNonStandalone => _isAndroidNonStandalone;

  @override
  bool get canPromptInstall => _canPromptInstall;

  @override
  void initialize({required void Function() onStateChanged}) {
    _onStateChanged = onStateChanged;
  }

  void simulatePromptAvailable() {
    _canPromptInstall = true;
    _onStateChanged?.call();
  }

  void simulateInstalled() {
    _isAndroidNonStandalone = false;
    _canPromptInstall = false;
    _onStateChanged?.call();
  }

  @override
  Future<bool> promptInstall() async {
    promptCallCount++;
    _isAndroidNonStandalone = false;
    _canPromptInstall = false;
    return true;
  }

  @override
  void dispose() {}
}

void main() {
  testWidgets('IosInstallBanner shows on non-standalone iOS Safari and dismisses', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          webPushClientProvider.overrideWithValue(
            _FakeWebPushClient(
              const PushEnvStatus(
                isPushSupported: false,
                isIosSafariNonStandalone: true,
                isStandalone: false,
                permission: PushPermissionState.unsupported,
              ),
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(body: IosInstallBanner()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Add to Home Screen'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    expect(find.textContaining('Add to Home Screen'), findsNothing);
  });

  testWidgets('IosInstallBanner stays hidden in standalone or desktop browsers', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          webPushClientProvider.overrideWithValue(
            _FakeWebPushClient(
              const PushEnvStatus(
                isPushSupported: true,
                isIosSafariNonStandalone: false,
                isStandalone: true,
                permission: PushPermissionState.promptNeeded,
              ),
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(body: IosInstallBanner()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Add to Home Screen'), findsNothing);
  });

  test('PushAlertsState.isAlertsEnabled requires granted permission and subscription', () {
    const disabled = PushAlertsState(
      env: PushEnvStatus(
        isPushSupported: true,
        isIosSafariNonStandalone: false,
        isStandalone: false,
        permission: PushPermissionState.granted,
      ),
      subscriptionCount: 0,
    );
    expect(disabled.isAlertsEnabled, isFalse);

    final enabled = disabled.copyWith(subscriptionCount: 1);
    expect(enabled.isAlertsEnabled, isTrue);
  });

  testWidgets(
      'AndroidInstallBanner shows manual instructions when prompt unavailable and dismisses',
      (WidgetTester tester) async {
    final client = _FakePwaInstallClient(
      isAndroidNonStandalone: true,
      canPromptInstall: false,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          pwaInstallClientProvider.overrideWithValue(client),
        ],
        child: const MaterialApp(
          home: Scaffold(body: AndroidInstallBanner()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Install app'), findsOneWidget);
    expect(find.text('Install'), findsNothing);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    expect(find.textContaining('Install app'), findsNothing);
  });

  testWidgets(
      'AndroidInstallBanner shows Install button when prompt available and triggers install',
      (WidgetTester tester) async {
    final client = _FakePwaInstallClient(
      isAndroidNonStandalone: true,
      canPromptInstall: true,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          pwaInstallClientProvider.overrideWithValue(client),
        ],
        child: const MaterialApp(
          home: Scaffold(body: AndroidInstallBanner()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Install'), findsOneWidget);

    await tester.tap(find.text('Install'));
    await tester.pumpAndSettle();

    expect(client.promptCallCount, 1);
    expect(find.text('Install'), findsNothing);
  });

  testWidgets(
      'AndroidInstallBanner upgrades to Install button and hides when installed',
      (WidgetTester tester) async {
    final client = _FakePwaInstallClient(
      isAndroidNonStandalone: true,
      canPromptInstall: false,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          pwaInstallClientProvider.overrideWithValue(client),
        ],
        child: const MaterialApp(
          home: Scaffold(body: AndroidInstallBanner()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Install app'), findsOneWidget);
    expect(find.text('Install'), findsNothing);

    client.simulatePromptAvailable();
    await tester.pumpAndSettle();

    expect(find.text('Install'), findsOneWidget);

    client.simulateInstalled();
    await tester.pumpAndSettle();

    expect(find.text('Install'), findsNothing);
    expect(find.textContaining('Install Loftpost'), findsNothing);
  });

  testWidgets('AndroidInstallBanner stays hidden in standalone or desktop browsers',
      (WidgetTester tester) async {
    final client = _FakePwaInstallClient(
      isAndroidNonStandalone: false,
      canPromptInstall: false,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          pwaInstallClientProvider.overrideWithValue(client),
        ],
        child: const MaterialApp(
          home: Scaffold(body: AndroidInstallBanner()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Install Loftpost'), findsNothing);
  });
}

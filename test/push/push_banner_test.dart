import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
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
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:loftpost/core/app_router.dart';
import 'package:loftpost/core/theme/app_theme.dart';
import 'package:loftpost/features/auth/auth_controller.dart';
import 'package:loftpost/features/auth/auth_models.dart';
import 'package:loftpost/features/flights/flight_models.dart';
import 'package:loftpost/features/flights/loft_controller.dart';
import 'package:material_ui/material_ui.dart';

class _FakeAuthController extends AuthController {
  _FakeAuthController(this._initialState);
  final AuthVaultState _initialState;

  @override
  AuthVaultState build() => _initialState;
}

class _FakeLoftController extends LoftController {
  _FakeLoftController(this._initialState);
  final LoftState _initialState;

  @override
  LoftState build() => _initialState;
}

void main() {
  testWidgets(
    'Reopens the first chat after switching to Profile or Map and returning to Messages',
    (tester) async {
      GoRouter.optionURLReflectsImperativeAPIs = true;
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final now = DateTime.utc(2026, 12, 14, 12, 0);
      const myUserId = 'me';
      const alice = PeerProfile(
        id: 'peer-1',
        username: 'alice',
        publicKey: 'pk-a',
        h3Cell: '89195da4b2fffff',
      );
      const bob = PeerProfile(
        id: 'peer-2',
        username: 'bob',
        publicKey: 'pk-b',
        h3Cell: '89195da4b2fffff',
      );

      final loftState = LoftState(
        nowUtc: now,
        contacts: const [alice, bob],
        flights: [
          FlightRecord(
            id: 'f1',
            senderId: alice.id,
            recipientId: myUserId,
            originLat: 51.5,
            originLng: -0.1,
            destLat: 48.8,
            destLng: 2.3,
            distanceMeters: 344000,
            sentAt: now.subtract(const Duration(minutes: 5)),
            deliverAt: now.subtract(const Duration(minutes: 1)),
          ),
          FlightRecord(
            id: 'f2',
            senderId: bob.id,
            recipientId: myUserId,
            originLat: 51.5,
            originLng: -0.1,
            destLat: 48.8,
            destLng: 2.3,
            distanceMeters: 344000,
            sentAt: now.subtract(const Duration(minutes: 10)),
            deliverAt: now.subtract(const Duration(minutes: 6)),
          ),
        ],
        decryptedById: const {
          'f1': 'Hi from Alice',
          'f2': 'Hi from Bob',
        },
      );

      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => _FakeAuthController(
              const AuthVaultState(
                stage: VaultStage.unlocked,
                userId: myUserId,
              ),
            ),
          ),
          loftControllerProvider.overrideWith(
            () => _FakeLoftController(loftState),
          ),
        ],
      );
      addTearDown(container.dispose);

      final router = container.read(appRouterProvider);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            theme: AppTheme.light(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open Messages and tap the first chat (@alice).
      await tester.tap(find.text('Messages'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('@alice'));
      await tester.pumpAndSettle();
      expect(find.text('Hi from Alice'), findsOneWidget);

      // Switch to Profile, then back to Messages, and tap @alice again.
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Messages'));
      await tester.pumpAndSettle();
      expect(find.text('@alice'), findsOneWidget);
      await tester.tap(find.text('@alice'));
      await tester.pumpAndSettle();
      expect(find.text('Hi from Alice'), findsOneWidget);

      // Switch to Map, then back to Messages, and tap @alice again.
      await tester.tap(find.text('Map'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Messages'));
      await tester.pumpAndSettle();
      expect(find.text('@alice'), findsOneWidget);
      await tester.tap(find.text('@alice'));
      await tester.pumpAndSettle();
      expect(find.text('Hi from Alice'), findsOneWidget);
    },
  );
}

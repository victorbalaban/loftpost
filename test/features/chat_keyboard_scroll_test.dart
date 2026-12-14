import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loftpost/core/theme/app_theme.dart';
import 'package:loftpost/features/auth/auth_controller.dart';
import 'package:loftpost/features/auth/auth_models.dart';
import 'package:loftpost/features/chat/e2ee_chat_view.dart';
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
    'Chat moves up when mobile keyboard opens and allows scrolling while open',
    (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        tester.view.resetViewInsets();
      });

      final now = DateTime.utc(2026, 12, 14, 12, 0);
      const myUserId = 'me';
      const peer = PeerProfile(
        id: 'peer-1',
        username: 'alice',
        publicKey: 'pk-alice',
        h3Cell: '89195da4b2fffff',
      );

      final flights = <FlightRecord>[];
      final decryptedById = <String, String>{};
      for (var i = 0; i < 25; i++) {
        final id = 'f$i';
        flights.add(
          FlightRecord(
            id: id,
            senderId: i.isEven ? myUserId : peer.id,
            recipientId: i.isEven ? peer.id : myUserId,
            originLat: 51.5,
            originLng: -0.1,
            destLat: 48.8,
            destLng: 2.3,
            distanceMeters: 344000,
            sentAt: now.subtract(Duration(minutes: 30 - i)),
            deliverAt: now.subtract(Duration(minutes: 29 - i)),
          ),
        );
        decryptedById[id] = 'Message $i';
      }

      final loftState = LoftState(
        nowUtc: now,
        contacts: const [peer],
        flights: flights,
        decryptedById: decryptedById,
      );

      await tester.pumpWidget(
        ProviderScope(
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
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(
              body: E2eeChatView(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open the conversation from mobile inbox.
      await tester.tap(find.text('@alice'));
      await tester.pumpAndSettle();

      // Latest message is visible at the bottom.
      expect(find.text('Message 24'), findsOneWidget);

      // Tap the message composer to open the keyboard and simulate mobile
      // keyboard insets shrinking the Scaffold body.
      await tester.tap(find.byType(TextField));
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();

      // Latest message remains visible above the composer & keyboard.
      expect(find.text('Message 24'), findsOneWidget);
      final latestRect = tester.getRect(find.text('Message 24'));
      final composerRect = tester.getRect(find.byType(TextField));
      expect(latestRect.bottom, lessThanOrEqualTo(composerRect.top));

      // Scrolling while the keyboard is open moves through older messages and
      // does not snap back to the bottom.
      final listFinder = find.byType(ListView);
      final scrollable = tester.state<ScrollableState>(
        find.descendant(of: listFinder, matching: find.byType(Scrollable)),
      );
      expect(scrollable.position.pixels, 0.0);

      await tester.drag(listFinder, const Offset(0, 350));
      await tester.pumpAndSettle();
      expect(scrollable.position.pixels, greaterThan(100.0));

      // Closing the keyboard and reopening it while scrolled up brings the
      // latest message back into view.
      FocusManager.instance.primaryFocus?.unfocus();
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      expect(scrollable.position.pixels, greaterThan(100.0));

      await tester.tap(find.byType(TextField));
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      expect(scrollable.position.pixels, 0.0);
      expect(find.text('Message 24'), findsOneWidget);

      // Keyboard uses newline action instead of send, and does not submit on enter.
      final composerField = tester.widget<TextField>(find.byType(TextField));
      expect(composerField.textInputAction, TextInputAction.newline);
      expect(composerField.keyboardType, TextInputType.multiline);
      expect(composerField.onSubmitted, isNull);
    },
  );
}

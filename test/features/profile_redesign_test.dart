import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loftpost/core/theme/app_theme.dart';
import 'package:loftpost/features/auth/auth_controller.dart';
import 'package:loftpost/features/auth/auth_models.dart';
import 'package:loftpost/features/flights/flight_gamification.dart';
import 'package:loftpost/features/flights/flight_models.dart';
import 'package:loftpost/features/flights/loft_controller.dart';
import 'package:loftpost/features/profile/friend_profile_sheet.dart';
import 'package:loftpost/features/profile/profile_avatars.dart';
import 'package:loftpost/features/profile/profile_view.dart';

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

FlightRecord _flight({
  required String id,
  required String senderId,
  required String recipientId,
  required double distanceMeters,
  required DateTime now,
}) {
  return FlightRecord(
    id: id,
    senderId: senderId,
    recipientId: recipientId,
    originLat: 51.5,
    originLng: -0.1,
    destLat: 48.8,
    destLng: 2.3,
    distanceMeters: distanceMeters,
    sentAt: now.subtract(const Duration(hours: 2)),
    deliverAt: now.subtract(const Duration(minutes: 10)),
  );
}

void main() {
  group('Profile models & avatars', () {
    test('UserProfile.fromJson parses customization fields and defaults', () {
      final full = UserProfile.fromJson({
        'id': 'u1',
        'username': 'alice',
        'public_key': 'pk1',
        'h3_cell': '89195da4b2fffff',
        'display_name': 'Alice Loft',
        'bio': 'Sending pigeons from London',
        'avatar_id': 'pigeon_owl',
      });
      expect(full.effectiveName, 'Alice Loft');
      expect(full.bio, 'Sending pigeons from London');
      expect(full.avatarId, 'pigeon_owl');

      final minimal = UserProfile.fromJson({
        'id': 'u2',
        'username': 'bob',
        'public_key': 'pk2',
      });
      expect(minimal.effectiveName, '@bob');
      expect(minimal.avatarId, 'pigeon_amber');
    });

    test('PeerProfile.fromJson parses customization fields', () {
      final peer = PeerProfile.fromJson({
        'id': 'p1',
        'username': 'charlie',
        'public_key': 'pk3',
        'display_name': 'Charlie',
        'bio': 'Rooftop flyer',
        'avatar_id': 'pigeon_teal',
      });
      expect(peer.effectiveName, 'Charlie');
      expect(peer.bio, 'Rooftop flyer');
      expect(peer.avatarId, 'pigeon_teal');
    });

    test('resolvePigeonAvatar falls back to default for unknown ids', () {
      expect(resolvePigeonAvatar(null).id, 'pigeon_amber');
      expect(resolvePigeonAvatar('unknown_id').id, 'pigeon_amber');
      expect(resolvePigeonAvatar('pigeon_owl').label, 'Night Owl');
    });
  });

  group('FlightStats rank progression', () {
    final now = DateTime.utc(2026, 12, 12, 12, 0);

    test('calculates Fresh Loft -> Skyline Navigator progress', () {
      final empty = FlightStats.fromFlights(const [], now);
      expect(empty.rankTitle, 'Fresh Loft');
      expect(empty.rankTierIndex, 0);
      expect(empty.nextRankTitle, 'Skyline Navigator');
      expect(empty.progressToNextRank, 0.0);
      expect(empty.kmToNextRank, 250.0);
      expect(empty.isMaxRank, isFalse);
    });

    test('calculates intermediate progress and max rank', () {
      final mid = FlightStats.fromFlights([
        _flight(
          id: 'f1',
          senderId: 'u1',
          recipientId: 'u2',
          distanceMeters: 125000,
          now: now,
        ),
      ], now);
      expect(mid.rankTitle, 'Rooftop Flyer');
      expect(mid.progressToNextRank, closeTo(0.5, 0.001));
      expect(mid.kmToNextRank, closeTo(125.0, 0.001));

      final max = FlightStats.fromFlights([
        _flight(
          id: 'f2',
          senderId: 'u1',
          recipientId: 'u2',
          distanceMeters: 10500000,
          now: now,
        ),
      ], now);
      expect(max.rankTitle, 'Globe-Trotter Flock');
      expect(max.isMaxRank, isTrue);
      expect(max.progressToNextRank, 1.0);
    });
  });

  group('ProfileView & FriendProfileSheet widgets', () {
    final now = DateTime.utc(2026, 12, 12, 12, 0);

    testWidgets('ProfileView renders header, KPIs, rank card, and friends',
        (tester) async {
      final authState = AuthVaultState(
        stage: VaultStage.unlocked,
        userId: 'u1',
        profile: const UserProfile(
          id: 'u1',
          username: 'alice',
          publicKey: 'pk1',
          displayName: 'Alice Mercer',
          bio: 'Rooftop courier',
          avatarId: 'pigeon_teal',
        ),
      );

      final loftState = LoftState(
        nowUtc: now,
        contacts: const [
          PeerProfile(
            id: 'u2',
            username: 'bob',
            publicKey: 'pk2',
            displayName: 'Bob Flyer',
            avatarId: 'pigeon_owl',
          ),
        ],
        friendships: [
          FriendshipRecord(
            id: 'fr1',
            requesterId: 'u1',
            addresseeId: 'u2',
            status: 'accepted',
            createdAt: now,
            peerId: 'u2',
            peerUsername: 'bob',
          ),
        ],
        flights: [
          _flight(
            id: 'f1',
            senderId: 'u1',
            recipientId: 'u2',
            distanceMeters: 100000,
            now: now,
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider
                .overrideWith(() => _FakeAuthController(authState)),
            loftControllerProvider
                .overrideWith(() => _FakeLoftController(loftState)),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: const Scaffold(body: ProfileView()),
          ),
        ),
      );

      expect(find.text('Alice Mercer'), findsOneWidget);
      expect(find.text('@alice'), findsOneWidget);
      expect(find.text('Rooftop courier'), findsOneWidget);
      expect(find.text('Edit Profile'), findsOneWidget);
      expect(find.text('Rooftop Flyer'), findsOneWidget);
      expect(find.text('100 km'), findsOneWidget);
      expect(find.text('150 km to Skyline Navigator'), findsOneWidget);
      expect(find.text('Bob Flyer'), findsOneWidget);
    });

    testWidgets(
        'ProfileView friend Send Pigeon opens chat with that friend instead of map',
        (tester) async {
      final authState = AuthVaultState(
        stage: VaultStage.unlocked,
        userId: 'u1',
        profile: const UserProfile(
          id: 'u1',
          username: 'alice',
          publicKey: 'pk1',
        ),
      );
      final loftState = LoftState(
        nowUtc: now,
        contacts: const [
          PeerProfile(
            id: 'u2',
            username: 'bob',
            publicKey: 'pk2',
            displayName: 'Bob Flyer',
          ),
        ],
        friendships: [
          FriendshipRecord(
            id: 'fr1',
            requesterId: 'u1',
            addresseeId: 'u2',
            status: 'accepted',
            createdAt: now,
            peerId: 'u2',
            peerUsername: 'bob',
          ),
        ],
      );

      var navigatedToMap = false;
      String? navigatedToChatPeerId;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider
                .overrideWith(() => _FakeAuthController(authState)),
            loftControllerProvider
                .overrideWith(() => _FakeLoftController(loftState)),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(
              body: ProfileView(
                onNavigateToMap: () => navigatedToMap = true,
                onNavigateToChat: (peerId) => navigatedToChatPeerId = peerId,
              ),
            ),
          ),
        ),
      );

      await tester.ensureVisible(find.text('Bob Flyer'));
      await tester.tap(find.text('Bob Flyer'));
      await tester.pumpAndSettle();

      expect(find.text('Send Pigeon to @bob'), findsOneWidget);
      await tester.tap(find.text('Send Pigeon to @bob'));
      await tester.pumpAndSettle();

      expect(navigatedToMap, isFalse);
      expect(navigatedToChatPeerId, 'u2');
    });

    testWidgets('FriendProfileSheet displays friend details and Send Pigeon',
        (tester) async {
      var sendTapped = false;
      final loftState = LoftState(
        nowUtc: now,
        contacts: const [
          PeerProfile(
            id: 'u2',
            username: 'bob',
            publicKey: 'pk2',
            displayName: 'Bob Flyer',
            bio: 'Owl fan',
            avatarId: 'pigeon_owl',
          ),
        ],
        flights: [
          _flight(
            id: 'f1',
            senderId: 'u1',
            recipientId: 'u2',
            distanceMeters: 50000,
            now: now,
          ),
        ],
      );

      final friendship = FriendshipRecord(
        id: 'fr1',
        requesterId: 'u1',
        addresseeId: 'u2',
        status: 'accepted',
        createdAt: now,
        peerId: 'u2',
        peerUsername: 'bob',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            loftControllerProvider
                .overrideWith(() => _FakeLoftController(loftState)),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(
              body: FriendProfileSheet(
                friendship: friendship,
                onSendPigeon: () => sendTapped = true,
              ),
            ),
          ),
        ),
      );

      expect(find.text('Bob Flyer'), findsOneWidget);
      expect(find.text('@bob'), findsOneWidget);
      expect(find.text('Owl fan'), findsOneWidget);
      expect(find.text('Send Pigeon to @bob'), findsOneWidget);

      await tester.tap(find.text('Send Pigeon to @bob'));
      await tester.pumpAndSettle();
      expect(sendTapped, isTrue);
    });
  });
}

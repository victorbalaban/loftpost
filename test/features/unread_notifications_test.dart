import 'package:flutter_test/flutter_test.dart';
import 'package:loftpost/features/flights/flight_models.dart';
import 'package:loftpost/features/flights/loft_controller.dart';

void main() {
  group('LoftState unread counts', () {
    const me = 'user-me';
    const alice = 'user-alice';
    const bob = 'user-bob';

    final now = DateTime.utc(2026, 12, 15, 12, 0);

    const contacts = [
      PeerProfile(id: alice, username: 'alice', publicKey: 'pk-a'),
      PeerProfile(id: bob, username: 'bob', publicKey: 'pk-b'),
    ];

    FlightRecord makeFlight({
      required String id,
      required String senderId,
      required String recipientId,
      required DateTime deliverAt,
    }) {
      return FlightRecord(
        id: id,
        senderId: senderId,
        recipientId: recipientId,
        originLat: 0,
        originLng: 0,
        destLat: 1,
        destLng: 1,
        distanceMeters: 1000,
        sentAt: deliverAt.subtract(const Duration(minutes: 5)),
        deliverAt: deliverAt,
      );
    }

    test('counts only landed incoming messages newer than cursor', () {
      final state = LoftState(
        nowUtc: now,
        contacts: contacts,
        hasLoadedReadCursors: true,
        lastReadAtByPeer: {
          alice: now.subtract(const Duration(minutes: 10)),
        },
        flights: [
          // Already read from Alice
          makeFlight(
            id: 'f1',
            senderId: alice,
            recipientId: me,
            deliverAt: now.subtract(const Duration(minutes: 15)),
          ),
          // Unread landed from Alice
          makeFlight(
            id: 'f2',
            senderId: alice,
            recipientId: me,
            deliverAt: now.subtract(const Duration(minutes: 2)),
          ),
          // Still in flight from Alice (not landed yet)
          makeFlight(
            id: 'f3',
            senderId: alice,
            recipientId: me,
            deliverAt: now.add(const Duration(minutes: 3)),
          ),
          // Outgoing from me to Alice (not unread)
          makeFlight(
            id: 'f4',
            senderId: me,
            recipientId: alice,
            deliverAt: now.subtract(const Duration(minutes: 1)),
          ),
          // Unread landed from Bob (no cursor yet)
          makeFlight(
            id: 'f5',
            senderId: bob,
            recipientId: me,
            deliverAt: now.subtract(const Duration(minutes: 4)),
          ),
        ],
      );

      expect(state.unreadCountForPeer(alice, me), 1);
      expect(state.unreadCountForPeer(bob, me), 1);
      expect(state.totalUnreadCount(me), 2);
    });

    test('returns 0 before read cursors have loaded', () {
      final state = LoftState(
        nowUtc: now,
        contacts: contacts,
        hasLoadedReadCursors: false,
        flights: [
          makeFlight(
            id: 'f1',
            senderId: alice,
            recipientId: me,
            deliverAt: now.subtract(const Duration(minutes: 2)),
          ),
        ],
      );

      expect(state.unreadCountForPeer(alice, me), 0);
      expect(state.totalUnreadCount(me), 0);
    });
  });
}

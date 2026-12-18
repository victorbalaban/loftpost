import 'package:supabase_flutter/supabase_flutter.dart';

import '../../geo/h3_location_service.dart';
import 'flight_models.dart';

class LoftRepository {
  LoftRepository(this._client);

  final SupabaseClient _client;

  Future<String?> fetchMyH3Cell(String userId) async {
    final row = await _client
        .from('profiles')
        .select('h3_cell')
        .eq('id', userId)
        .maybeSingle();
    return row?['h3_cell'] as String?;
  }

  Future<void> syncH3Location({
    required String userId,
    required SnappedLocation snapped,
  }) async {
    await _client.from('profiles').update({
      'h3_cell': snapped.h3Cell,
      'approx_point': snapped.postGisWkt,
    }).eq('id', userId);
  }

  Future<List<PeerProfile>> fetchContacts({required String excludeUserId}) async {
    final rows = await _client
        .from('profiles')
        .select('id, username, public_key, h3_cell, display_name, bio, avatar_id')
        .neq('id', excludeUserId)
        .order('username');
    return rows.map(PeerProfile.fromJson).toList(growable: false);
  }

  Future<List<FriendshipRecord>> fetchFriendships() async {
    final result = await _client.rpc('list_friendships');
    final list = result as List<dynamic>;
    return list
        .map((row) =>
            FriendshipRecord.fromJson(Map<String, dynamic>.from(row as Map)))
        .toList(growable: false);
  }

  Future<FriendshipRecord> requestFriendByUsername(String username) async {
    final result = await _client.rpc(
      'request_friend_by_username',
      params: {'p_username': username.trim()},
    );
    final list = result as List<dynamic>;
    if (list.isEmpty) {
      throw StateError('request_friend_by_username returned no record.');
    }
    return FriendshipRecord.fromJson(
      Map<String, dynamic>.from(list.first as Map),
    );
  }

  Future<void> acceptFriendRequest(String friendshipId) async {
    await _client.rpc(
      'accept_friend_request',
      params: {'p_friendship_id': friendshipId},
    );
  }

  Future<void> removeFriendship(String friendshipId) async {
    await _client.from('friendships').delete().eq('id', friendshipId);
  }

  Future<List<FlightRecord>> fetchFlightsInProgress() async {
    final rows = await _client
        .from('flights_in_progress')
        .select(
          'id, sender_id, recipient_id, origin_lat, origin_lng, '
          'dest_lat, dest_lng, distance_meters, sent_at, deliver_at',
        )
        .order('sent_at', ascending: false)
        .limit(200);
    return rows.map(FlightRecord.fromJson).toList(growable: false);
  }

  Future<List<MessageRow>> fetchUnlockedMessages() async {
    final rows = await _client
        .from('messages')
        .select('id, sender_id, recipient_id, ciphertext, nonce, sent_at, deliver_at')
        .order('sent_at', ascending: false)
        .limit(500);
    return rows.reversed.map(MessageRow.fromJson).toList(growable: false);
  }

  Future<Map<String, DateTime>> fetchReadCursors() async {
    final rows = await _client
        .from('chat_read_cursors')
        .select('peer_id, last_read_at');
    return {
      for (final row in rows)
        row['peer_id'] as String:
            DateTime.parse(row['last_read_at'] as String).toUtc(),
    };
  }

  Future<void> upsertReadCursor({
    required String userId,
    required String peerId,
    required DateTime lastReadAt,
  }) async {
    await _client.from('chat_read_cursors').upsert(
      {
        'user_id': userId,
        'peer_id': peerId,
        'last_read_at': lastReadAt.toUtc().toIso8601String(),
      },
      onConflict: 'user_id,peer_id',
    );
  }

  Future<FlightRecord> sendPigeon({
    required String recipientId,
    required String ciphertextBase64,
    required String nonceBase64,
  }) async {
    final result = await _client.rpc(
      'send_pigeon',
      params: {
        'p_recipient_id': recipientId,
        'p_ciphertext': ciphertextBase64,
        'p_nonce': nonceBase64,
      },
    );
    final list = result as List<dynamic>;
    if (list.isEmpty) {
      throw StateError('send_pigeon RPC returned no flight metadata.');
    }
    return FlightRecord.fromJson(Map<String, dynamic>.from(list.first as Map));
  }

  /// Opens a Realtime Broadcast channel for payload-free flight launch pings.
  RealtimeChannel subscribeFlightPings({
    required String myUserId,
    required void Function() onIncomingFlightPing,
  }) {
    final channel = _client.channel('loftpost:flights:$myUserId');
    channel
        .onBroadcast(
          event: 'pigeon_launched',
          callback: (_) => onIncomingFlightPing(),
        )
        .subscribe();
    return channel;
  }

  Future<void> broadcastFlightPing({required String recipientId}) async {
    final channel = _client.channel('loftpost:flights:$recipientId');
    try {
      await channel.sendBroadcastMessage(
        event: 'pigeon_launched',
        payload: {'ts': DateTime.now().toUtc().toIso8601String()},
      );
    } catch (_) {
      // Non-fatal: periodic polling and manual refresh still pick up new flights.
    } finally {
      await _client.removeChannel(channel);
    }
  }
}

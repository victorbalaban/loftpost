import 'package:latlong2/latlong.dart';

import '../../geo/great_circle.dart';

class PeerProfile {
  const PeerProfile({
    required this.id,
    required this.username,
    required this.publicKey,
    this.h3Cell,
    this.displayName,
    this.bio,
    this.avatarId = 'pigeon_amber',
  });

  final String id;
  final String username;
  final String publicKey;
  final String? h3Cell;
  final String? displayName;
  final String? bio;
  final String avatarId;

  bool get hasLocation => h3Cell != null && h3Cell!.isNotEmpty;

  String get effectiveName =>
      (displayName != null && displayName!.trim().isNotEmpty)
          ? displayName!.trim()
          : '@$username';

  factory PeerProfile.fromJson(Map<String, dynamic> json) {
    return PeerProfile(
      id: json['id'] as String,
      username: json['username'] as String,
      publicKey: json['public_key'] as String,
      h3Cell: json['h3_cell'] as String?,
      displayName: json['display_name'] as String?,
      bio: json['bio'] as String?,
      avatarId: (json['avatar_id'] as String?) ?? 'pigeon_amber',
    );
  }
}

class FlightRecord {
  const FlightRecord({
    required this.id,
    required this.senderId,
    required this.recipientId,
    required this.originLat,
    required this.originLng,
    required this.destLat,
    required this.destLng,
    required this.distanceMeters,
    required this.sentAt,
    required this.deliverAt,
  });

  final String id;
  final String senderId;
  final String recipientId;
  final double originLat;
  final double originLng;
  final double destLat;
  final double destLng;
  final double distanceMeters;
  final DateTime sentAt;
  final DateTime deliverAt;

  LatLng get origin => LatLng(originLat, originLng);
  LatLng get destination => LatLng(destLat, destLng);

  bool isLandedAt(DateTime nowUtc) => !nowUtc.isBefore(deliverAt);

  Duration remainingAt(DateTime nowUtc) {
    final diff = deliverAt.difference(nowUtc);
    return diff.isNegative ? Duration.zero : diff;
  }

  double progressAt(DateTime nowUtc) {
    final totalMs = deliverAt.difference(sentAt).inMilliseconds;
    if (totalMs <= 0) return 1.0;
    final elapsedMs = nowUtc.difference(sentAt).inMilliseconds;
    return (elapsedMs / totalMs).clamp(0.0, 1.0);
  }

  LatLng positionAt(DateTime nowUtc) =>
      GreatCircle.interpolate(origin, destination, progressAt(nowUtc));

  double bearingAt(DateTime nowUtc) {
    final current = positionAt(nowUtc);
    if (GreatCircle.distanceMeters(current, destination) < 1.0) {
      return GreatCircle.bearingDegrees(origin, destination);
    }
    return GreatCircle.bearingDegrees(current, destination);
  }

  factory FlightRecord.fromJson(Map<String, dynamic> json) {
    return FlightRecord(
      id: json['id'] as String,
      senderId: json['sender_id'] as String,
      recipientId: json['recipient_id'] as String,
      originLat: (json['origin_lat'] as num).toDouble(),
      originLng: (json['origin_lng'] as num).toDouble(),
      destLat: (json['dest_lat'] as num).toDouble(),
      destLng: (json['dest_lng'] as num).toDouble(),
      distanceMeters: (json['distance_meters'] as num?)?.toDouble() ?? 0.0,
      sentAt: DateTime.parse(json['sent_at'] as String).toUtc(),
      deliverAt: DateTime.parse(json['deliver_at'] as String).toUtc(),
    );
  }
}

class FriendshipRecord {
  const FriendshipRecord({
    required this.id,
    required this.requesterId,
    required this.addresseeId,
    required this.status,
    required this.createdAt,
    required this.peerId,
    required this.peerUsername,
  });

  final String id;
  final String requesterId;
  final String addresseeId;
  final String status;
  final DateTime createdAt;
  final String peerId;
  final String peerUsername;

  bool get isPending => status == 'pending';
  bool get isAccepted => status == 'accepted';
  bool isIncomingFor(String userId) => isPending && addresseeId == userId;
  bool isOutgoingFor(String userId) => isPending && requesterId == userId;

  factory FriendshipRecord.fromJson(Map<String, dynamic> json) {
    return FriendshipRecord(
      id: json['id'] as String,
      requesterId: json['requester_id'] as String,
      addresseeId: json['addressee_id'] as String,
      status: json['status'] as String,
      createdAt: DateTime.parse(json['created_at'] as String).toUtc(),
      peerId: json['peer_id'] as String,
      peerUsername: json['peer_username'] as String,
    );
  }
}

class MessageRow {
  const MessageRow({
    required this.id,
    required this.senderId,
    required this.recipientId,
    required this.ciphertext,
    required this.nonce,
    required this.sentAt,
    required this.deliverAt,
  });

  final String id;
  final String senderId;
  final String recipientId;
  final String ciphertext;
  final String nonce;
  final DateTime sentAt;
  final DateTime deliverAt;

  factory MessageRow.fromJson(Map<String, dynamic> json) {
    return MessageRow(
      id: json['id'] as String,
      senderId: json['sender_id'] as String,
      recipientId: json['recipient_id'] as String,
      ciphertext: json['ciphertext'] as String,
      nonce: json['nonce'] as String,
      sentAt: DateTime.parse(json['sent_at'] as String).toUtc(),
      deliverAt: DateTime.parse(json['deliver_at'] as String).toUtc(),
    );
  }
}

import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase_provider.dart';
import '../../core/time_format.dart';
import '../../crypto/e2ee_service.dart';
import '../../geo/great_circle.dart';
import '../../geo/h3_location_service.dart';
import '../auth/auth_controller.dart';
import '../auth/auth_models.dart';
import 'flight_models.dart';
import 'loft_repository.dart';
import 'weather_wind_service.dart';

final h3LocationServiceProvider =
    Provider<H3LocationService>((ref) => H3LocationService());

final weatherWindServiceProvider =
    Provider<WeatherWindService>((ref) => WeatherWindService());

final loftRepositoryProvider = Provider<LoftRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) return null;
  return LoftRepository(client);
});

class ArrivalCue {
  const ArrivalCue({
    required this.flightId,
    required this.senderId,
    required this.senderName,
    required this.arrivedAt,
  });

  final String flightId;
  final String senderId;
  final String senderName;
  final DateTime arrivedAt;
}

class LoftState {
  const LoftState({
    this.myLocation,
    this.contacts = const <PeerProfile>[],
    this.friendships = const <FriendshipRecord>[],
    this.selectedPeerId,
    this.flights = const <FlightRecord>[],
    this.messagesById = const <String, MessageRow>{},
    this.decryptedById = const <String, String>{},
    this.failedDecryptIds = const <String>{},
    this.windByFlightId = const <String, WindCondition>{},
    this.lastReadAtByPeer = const <String, DateTime>{},
    this.hasLoadedReadCursors = false,
    this.latestArrivalCue,
    required this.nowUtc,
    this.isLoading = false,
    this.isSyncingLocation = false,
    this.isSending = false,
    this.statusMessage,
    this.errorMessage,
  });

  final SnappedLocation? myLocation;
  final List<PeerProfile> contacts;
  final List<FriendshipRecord> friendships;
  final String? selectedPeerId;
  final List<FlightRecord> flights;
  final Map<String, MessageRow> messagesById;
  final Map<String, String> decryptedById;
  final Set<String> failedDecryptIds;
  final Map<String, WindCondition> windByFlightId;
  final Map<String, DateTime> lastReadAtByPeer;
  final bool hasLoadedReadCursors;
  final ArrivalCue? latestArrivalCue;
  final DateTime nowUtc;
  final bool isLoading;
  final bool isSyncingLocation;
  final bool isSending;
  final String? statusMessage;
  final String? errorMessage;

  List<FlightRecord> get activeFlights =>
      flights.where((f) => !f.isLandedAt(nowUtc)).toList(growable: false);

  List<FriendshipRecord> incomingRequests(String myUserId) => friendships
      .where((f) => f.isIncomingFor(myUserId))
      .toList(growable: false);

  List<FriendshipRecord> outgoingRequests(String myUserId) => friendships
      .where((f) => f.isOutgoingFor(myUserId))
      .toList(growable: false);

  List<FriendshipRecord> get acceptedFriendships =>
      friendships.where((f) => f.isAccepted).toList(growable: false);

  PeerProfile? get selectedPeer {
    if (selectedPeerId == null) return null;
    return contacts.where((c) => c.id == selectedPeerId).firstOrNull;
  }

  int unreadCountForPeer(String peerId, String? myUserId) {
    if (!hasLoadedReadCursors || myUserId == null) return 0;
    final cursor = lastReadAtByPeer[peerId];
    var count = 0;
    for (final f in flights) {
      if (f.senderId == peerId &&
          f.recipientId == myUserId &&
          f.isLandedAt(nowUtc) &&
          (cursor == null || f.deliverAt.isAfter(cursor))) {
        count++;
      }
    }
    return count;
  }

  int totalUnreadCount(String? myUserId) {
    if (!hasLoadedReadCursors || myUserId == null) return 0;
    final contactIds = {for (final c in contacts) c.id};
    var count = 0;
    for (final f in flights) {
      if (f.recipientId != myUserId || !f.isLandedAt(nowUtc)) continue;
      if (!contactIds.contains(f.senderId)) continue;
      final cursor = lastReadAtByPeer[f.senderId];
      if (cursor == null || f.deliverAt.isAfter(cursor)) {
        count++;
      }
    }
    return count;
  }

  LoftState copyWith({
    SnappedLocation? myLocation,
    List<PeerProfile>? contacts,
    List<FriendshipRecord>? friendships,
    String? selectedPeerId,
    bool clearSelectedPeer = false,
    List<FlightRecord>? flights,
    Map<String, MessageRow>? messagesById,
    Map<String, String>? decryptedById,
    Set<String>? failedDecryptIds,
    Map<String, WindCondition>? windByFlightId,
    Map<String, DateTime>? lastReadAtByPeer,
    bool? hasLoadedReadCursors,
    ArrivalCue? latestArrivalCue,
    DateTime? nowUtc,
    bool? isLoading,
    bool? isSyncingLocation,
    bool? isSending,
    String? statusMessage,
    bool clearStatus = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return LoftState(
      myLocation: myLocation ?? this.myLocation,
      contacts: contacts ?? this.contacts,
      friendships: friendships ?? this.friendships,
      selectedPeerId:
          clearSelectedPeer ? null : (selectedPeerId ?? this.selectedPeerId),
      flights: flights ?? this.flights,
      messagesById: messagesById ?? this.messagesById,
      decryptedById: decryptedById ?? this.decryptedById,
      failedDecryptIds: failedDecryptIds ?? this.failedDecryptIds,
      windByFlightId: windByFlightId ?? this.windByFlightId,
      lastReadAtByPeer: lastReadAtByPeer ?? this.lastReadAtByPeer,
      hasLoadedReadCursors: hasLoadedReadCursors ?? this.hasLoadedReadCursors,
      latestArrivalCue: latestArrivalCue ?? this.latestArrivalCue,
      nowUtc: nowUtc ?? this.nowUtc,
      isLoading: isLoading ?? this.isLoading,
      isSyncingLocation: isSyncingLocation ?? this.isSyncingLocation,
      isSending: isSending ?? this.isSending,
      statusMessage: clearStatus ? null : (statusMessage ?? this.statusMessage),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final loftControllerProvider =
    NotifierProvider<LoftController, LoftState>(LoftController.new);

class LoftController extends Notifier<LoftState> {
  static const Duration _statusDismissDuration = Duration(seconds: 5);

  Timer? _animationTimer;
  Timer? _syncTimer;
  Timer? _statusDismissTimer;
  RealtimeChannel? _pingChannel;
  SupabaseClient? _supabaseClient;
  final Set<String> _fetchedAfterLandingIds = <String>{};
  final Set<String> _knownLandedIncomingIds = <String>{};
  bool _hasSeededLandedIncoming = false;

  @override
  LoftState build() {
    final authKey = ref.watch(
      authControllerProvider.select(
        (v) => (stage: v.stage, userId: v.userId, identity: v.identity),
      ),
    );
    final repo = ref.watch(loftRepositoryProvider);
    _supabaseClient = ref.read(supabaseClientProvider);

    _cleanupTimers();
    _fetchedAfterLandingIds.clear();
    _knownLandedIncomingIds.clear();
    _hasSeededLandedIncoming = false;
    ref.onDispose(_cleanupTimers);

    final initial = LoftState(nowUtc: DateTime.now().toUtc());
    if (authKey.stage != VaultStage.unlocked ||
        repo == null ||
        authKey.userId == null) {
      return initial;
    }

    final vault = ref.read(authControllerProvider);
    Future.microtask(() => _bootstrapUnlockedSession(vault));
    return initial.copyWith(isLoading: true);
  }

  void _cleanupTimers() {
    _animationTimer?.cancel();
    _animationTimer = null;
    _syncTimer?.cancel();
    _syncTimer = null;
    _statusDismissTimer?.cancel();
    _statusDismissTimer = null;
    final channel = _pingChannel;
    _pingChannel = null;
    if (channel != null) {
      _supabaseClient?.removeChannel(channel);
    }
  }

  Future<void> _bootstrapUnlockedSession(AuthVaultState vault) async {
    final repo = ref.read(loftRepositoryProvider);
    final h3Service = ref.read(h3LocationServiceProvider);
    final userId = vault.userId;
    if (repo == null || userId == null) return;

    SnappedLocation? restoredLocation;
    var storedH3 = vault.profile?.h3Cell;
    if (storedH3 == null || storedH3.isEmpty) {
      try {
        storedH3 = await repo.fetchMyH3Cell(userId);
      } catch (_) {
        // Non-fatal if profile cell cannot be fetched yet.
      }
    }
    if (storedH3 != null && storedH3.isNotEmpty) {
      try {
        restoredLocation = await h3Service.fromH3Cell(storedH3);
      } catch (_) {
        // Non-fatal if H3 cell cannot be restored yet.
      }
    }
    if (restoredLocation != null) {
      state = state.copyWith(myLocation: restoredLocation);
      if (vault.profile?.h3Cell != restoredLocation.h3Cell) {
        ref
            .read(authControllerProvider.notifier)
            .updateProfileH3Cell(restoredLocation.h3Cell);
      }
    }

    if (await h3Service.hasLocationPermission()) {
      unawaited(syncForegroundLocation(silent: true));
    }

    _pingChannel = repo.subscribeFlightPings(
      myUserId: userId,
      onIncomingFlightPing: () => refreshAll(silent: true),
    );

    _syncTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => refreshAll(silent: true),
    );

    _animationTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _onTick(),
    );

    await refreshAll();
  }

  void _onTick() {
    final now = DateTime.now().toUtc();
    final cue = _detectNewArrivalCue(
      flights: state.flights,
      contacts: state.contacts,
      lastReadAtByPeer: state.lastReadAtByPeer,
      nowUtc: now,
    );
    state = state.copyWith(nowUtc: now, latestArrivalCue: cue);

    // When a flight crosses its deliver_at timestamp and we haven't fetched its
    // newly unlocked ciphertext from RLS yet, pull messages automatically.
    final needsUnlockFetch = state.flights.any(
      (f) =>
          f.isLandedAt(now) &&
          !state.messagesById.containsKey(f.id) &&
          !_fetchedAfterLandingIds.contains(f.id),
    );
    if (needsUnlockFetch) {
      for (final f in state.flights.where((f) => f.isLandedAt(now))) {
        _fetchedAfterLandingIds.add(f.id);
      }
      refreshMessages();
    }
  }

  ArrivalCue? _detectNewArrivalCue({
    required List<FlightRecord> flights,
    required List<PeerProfile> contacts,
    required Map<String, DateTime> lastReadAtByPeer,
    required DateTime nowUtc,
  }) {
    final myUserId = ref.read(authControllerProvider).userId;
    if (myUserId == null) return null;

    if (!_hasSeededLandedIncoming) {
      for (final f in flights) {
        if (f.recipientId == myUserId && f.isLandedAt(nowUtc)) {
          _knownLandedIncomingIds.add(f.id);
        }
      }
      _hasSeededLandedIncoming = true;
      return null;
    }

    ArrivalCue? cue;
    final contactsById = {for (final c in contacts) c.id: c};
    for (final f in flights) {
      if (f.recipientId != myUserId || !f.isLandedAt(nowUtc)) continue;
      if (!_knownLandedIncomingIds.add(f.id)) continue;

      final cursor = lastReadAtByPeer[f.senderId];
      if (cursor != null && !f.deliverAt.isAfter(cursor)) continue;

      final sender = contactsById[f.senderId];
      cue = ArrivalCue(
        flightId: f.id,
        senderId: f.senderId,
        senderName: sender?.effectiveName ?? 'a friend',
        arrivedAt: nowUtc,
      );
    }
    return cue;
  }

  Future<void> refreshAll({bool silent = false}) async {
    final repo = ref.read(loftRepositoryProvider);
    final vault = ref.read(authControllerProvider);
    final userId = vault.userId;
    if (repo == null || userId == null || vault.stage != VaultStage.unlocked) {
      return;
    }

    if (!silent) {
      state = state.copyWith(isLoading: true, clearError: true);
    }

    try {
      final results = await Future.wait([
        repo.fetchContacts(excludeUserId: userId),
        repo.fetchFriendships(),
        repo.fetchFlightsInProgress(),
        repo.fetchUnlockedMessages(),
        repo.fetchReadCursors().catchError((_) => <String, DateTime>{}),
      ]);

      final contacts = results[0] as List<PeerProfile>;
      final friendships = results[1] as List<FriendshipRecord>;
      final flights = results[2] as List<FlightRecord>;
      final messages = results[3] as List<MessageRow>;
      final serverCursors = results[4] as Map<String, DateTime>;
      final mergedCursors = <String, DateTime>{...serverCursors};
      for (final entry in state.lastReadAtByPeer.entries) {
        final existing = mergedCursors[entry.key];
        if (existing == null || entry.value.isAfter(existing)) {
          mergedCursors[entry.key] = entry.value;
        }
      }

      final currentStillValid = state.selectedPeerId != null &&
          contacts.any((c) => c.id == state.selectedPeerId);
      final selectedPeerId = currentStillValid
          ? state.selectedPeerId
          : (contacts.isNotEmpty ? contacts.first.id : null);

      final decrypted = await _decryptMessages(
        messages: messages,
        contacts: contacts,
        vault: vault,
      );

      final nowUtc = DateTime.now().toUtc();
      final arrivalCue = _detectNewArrivalCue(
        flights: flights,
        contacts: contacts,
        lastReadAtByPeer: mergedCursors,
        nowUtc: nowUtc,
      );

      state = state.copyWith(
        contacts: contacts,
        friendships: friendships,
        selectedPeerId: selectedPeerId,
        clearSelectedPeer: selectedPeerId == null,
        flights: flights,
        messagesById: {for (final m in messages) m.id: m},
        decryptedById: decrypted.texts,
        failedDecryptIds: decrypted.failedIds,
        lastReadAtByPeer: mergedCursors,
        hasLoadedReadCursors: true,
        latestArrivalCue: arrivalCue,
        nowUtc: nowUtc,
        isLoading: false,
      );

      for (final flight in flights.where((f) => !f.isLandedAt(state.nowUtc))) {
        if (!state.windByFlightId.containsKey(flight.id)) {
          unawaited(_fetchWind(flight));
        }
      }
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Sync failed: $e',
      );
    }
  }

  Future<void> refreshMessages() async {
    final repo = ref.read(loftRepositoryProvider);
    final vault = ref.read(authControllerProvider);
    if (repo == null || vault.stage != VaultStage.unlocked) return;

    try {
      final messages = await repo.fetchUnlockedMessages();
      final decrypted = await _decryptMessages(
        messages: messages,
        contacts: state.contacts,
        vault: vault,
      );
      state = state.copyWith(
        messagesById: {for (final m in messages) m.id: m},
        decryptedById: decrypted.texts,
        failedDecryptIds: decrypted.failedIds,
        nowUtc: DateTime.now().toUtc(),
      );
    } catch (_) {
      // Will retry on next periodic sync.
    }
  }

  static List<int> _messageAad({
    required String senderId,
    required String recipientId,
  }) =>
      utf8.encode('$senderId:$recipientId');

  void clearError() {
    if (state.errorMessage == null) return;
    state = state.copyWith(clearError: true);
  }

  String _friendlySendError(Object error) {
    final raw = error.toString();
    if (raw.contains('PIGEON_NEEDS_REST')) {
      return 'Your pigeon needs a rest! Give it a moment before sending another.';
    }
    if (raw.contains('NO_PIGEONS_AVAILABLE')) {
      return "You've got no pigeons available to send right now. Wait a bit for one to return!";
    }
    if (raw.contains('PIGEON_TOO_HEAVY')) {
      return 'That scroll is too heavy for a pigeon to carry! Try shortening your message.';
    }
    return 'Could not launch pigeon: $error';
  }

  Future<({Map<String, String> texts, Set<String> failedIds})>
      _decryptMessages({
    required List<MessageRow> messages,
    required List<PeerProfile> contacts,
    required AuthVaultState vault,
  }) async {
    final identity = vault.identity;
    final myUserId = vault.userId;
    if (identity == null || myUserId == null) {
      return (texts: const <String, String>{}, failedIds: const <String>{});
    }

    final e2ee = ref.read(e2eeServiceProvider);
    final contactMap = {for (final c in contacts) c.id: c};
    final texts = <String, String>{...state.decryptedById};
    final failedIds = <String>{};

    for (final msg in messages) {
      if (texts.containsKey(msg.id)) continue;

      final peerId = msg.senderId == myUserId ? msg.recipientId : msg.senderId;
      final peer = contactMap[peerId];
      if (peer == null) {
        failedIds.add(msg.id);
        continue;
      }

      try {
        final clear = await e2ee.decryptMessage(
          payload: EncryptedPayload(
            ciphertextBase64: msg.ciphertext,
            nonceBase64: msg.nonce,
          ),
          myKeyPair: identity.keyPair,
          peerPublicKeyBase64: peer.publicKey,
          aad: _messageAad(
            senderId: msg.senderId,
            recipientId: msg.recipientId,
          ),
        );
        texts[msg.id] = clear;
      } catch (_) {
        failedIds.add(msg.id);
      }
    }

    return (texts: texts, failedIds: failedIds);
  }

  Future<SnappedLocation?> syncForegroundLocation({bool silent = false}) async {
    final repo = ref.read(loftRepositoryProvider);
    final h3Service = ref.read(h3LocationServiceProvider);
    final userId = ref.read(authControllerProvider).userId;
    if (repo == null || userId == null) return null;

    state = state.copyWith(
      isSyncingLocation: true,
      clearError: !silent,
      clearStatus: !silent,
    );

    try {
      final snapped = await h3Service.acquireCoarseSnappedLocation();
      await repo.syncH3Location(userId: userId, snapped: snapped);
      ref
          .read(authControllerProvider.notifier)
          .updateProfileH3Cell(snapped.h3Cell);
      state = state.copyWith(
        myLocation: snapped,
        isSyncingLocation: false,
      );
      return snapped;
    } catch (e) {
      state = state.copyWith(
        isSyncingLocation: false,
        errorMessage: silent ? null : '$e',
      );
      return null;
    }
  }

  Future<void> applyCityPreset(CoarseCityPreset preset) async {
    final repo = ref.read(loftRepositoryProvider);
    final h3Service = ref.read(h3LocationServiceProvider);
    final userId = ref.read(authControllerProvider).userId;
    if (repo == null || userId == null) return;

    state = state.copyWith(
      isSyncingLocation: true,
      clearError: true,
      clearStatus: true,
    );

    try {
      final snapped = await h3Service.snapCoordinates(
        latitude: preset.lat,
        longitude: preset.lng,
      );
      await repo.syncH3Location(userId: userId, snapped: snapped);
      ref
          .read(authControllerProvider.notifier)
          .updateProfileH3Cell(snapped.h3Cell);
      state = state.copyWith(
        myLocation: snapped,
        isSyncingLocation: false,
      );
    } catch (e) {
      state = state.copyWith(
        isSyncingLocation: false,
        errorMessage: 'Failed to set city location: $e',
      );
    }
  }

  void selectPeer(String? peerId) {
    state = state.copyWith(selectedPeerId: peerId, clearError: true);
  }

  Future<void> markPeerAsRead(String peerId) async {
    final myUserId = ref.read(authControllerProvider).userId;
    if (myUserId == null || peerId == myUserId) return;
    if (state.unreadCountForPeer(peerId, myUserId) == 0 &&
        state.lastReadAtByPeer.containsKey(peerId)) {
      return;
    }

    var cursorTime = DateTime.now().toUtc();
    for (final f in state.flights) {
      if (f.senderId == peerId &&
          f.recipientId == myUserId &&
          f.isLandedAt(state.nowUtc) &&
          f.deliverAt.isAfter(cursorTime)) {
        cursorTime = f.deliverAt;
      }
    }

    final existing = state.lastReadAtByPeer[peerId];
    if (existing != null && !cursorTime.isAfter(existing)) {
      return;
    }

    final updated = Map<String, DateTime>.from(state.lastReadAtByPeer)
      ..[peerId] = cursorTime;
    state = state.copyWith(lastReadAtByPeer: updated);

    final repo = ref.read(loftRepositoryProvider);
    if (repo == null) return;
    try {
      await repo.upsertReadCursor(
        userId: myUserId,
        peerId: peerId,
        lastReadAt: cursorTime,
      );
    } catch (_) {
      // Optimistic local cursor remains; next refresh/open will retry.
    }
  }

  Future<bool> sendEncryptedMessage({
    required PeerProfile recipient,
    required String plaintext,
  }) async {
    final trimmed = plaintext.trim();
    if (trimmed.isEmpty) return false;

    final repo = ref.read(loftRepositoryProvider);
    final vault = ref.read(authControllerProvider);
    final identity = vault.identity;
    final myUserId = ref.read(authControllerProvider).userId;
    if (repo == null || identity == null || myUserId == null) return false;

    state = state.copyWith(
      isSending: true,
      clearError: true,
      clearStatus: true,
    );

    try {
      if (state.myLocation == null) {
        final snapped = await syncForegroundLocation();
        if (snapped == null) {
          state = state.copyWith(isSending: false);
          return false;
        }
      }

      final e2ee = ref.read(e2eeServiceProvider);
      final encrypted = await e2ee.encryptMessage(
        plaintext: trimmed,
        myKeyPair: identity.keyPair,
        peerPublicKeyBase64: recipient.publicKey,
        aad: _messageAad(
          senderId: myUserId,
          recipientId: recipient.id,
        ),
      );

      final flight = await repo.sendPigeon(
        recipientId: recipient.id,
        ciphertextBase64: encrypted.ciphertextBase64,
        nonceBase64: encrypted.nonceBase64,
      );

      await repo.broadcastFlightPing(recipientId: recipient.id);
      await refreshAll(silent: true);

      final km = (flight.distanceMeters / 1000).toStringAsFixed(1);
      final eta = flight.remainingAt(DateTime.now().toUtc());
      state = state.copyWith(
        isSending: false,
        statusMessage:
            'Pigeon launched to @${recipient.username} ($km km, arrives in ~${EuTimeFormat.formatDuration(eta)} at ${EuTimeFormat.formatTime(flight.deliverAt)}).',
      );
      _scheduleStatusDismiss();
      return true;
    } catch (e) {
      state = state.copyWith(
        isSending: false,
        errorMessage: _friendlySendError(e),
      );
      return false;
    }
  }

  Future<String?> sendFriendRequest(String username) async {
    final repo = ref.read(loftRepositoryProvider);
    if (repo == null) return 'Not connected.';
    final clean = username.trim().replaceFirst(RegExp(r'^@+'), '');
    if (!RegExp(r'^[a-zA-Z0-9_.-]{2,32}$').hasMatch(clean)) {
      return 'Enter a valid username (2–32 chars: letters, numbers, _ . -).';
    }

    try {
      final record = await repo.requestFriendByUsername(clean);
      await refreshAll(silent: true);
      state = state.copyWith(
        statusMessage: record.isAccepted
            ? 'You are now friends with @${record.peerUsername}!'
            : 'Friend request sent to @${record.peerUsername}.',
        clearError: true,
      );
      _scheduleStatusDismiss();
      return null;
    } on PostgrestException catch (e) {
      return e.message;
    } catch (e) {
      return 'Could not send friend request: $e';
    }
  }

  Future<void> acceptFriendRequest(FriendshipRecord request) async {
    final repo = ref.read(loftRepositoryProvider);
    if (repo == null) return;
    try {
      await repo.acceptFriendRequest(request.id);
      await refreshAll(silent: true);
      state = state.copyWith(
        statusMessage: 'Accepted @${request.peerUsername}.',
        clearError: true,
      );
      _scheduleStatusDismiss();
    } on PostgrestException catch (e) {
      state = state.copyWith(errorMessage: e.message);
    } catch (e) {
      state = state.copyWith(errorMessage: 'Could not accept request: $e');
    }
  }

  Future<void> removeFriendship(FriendshipRecord friendship) async {
    final repo = ref.read(loftRepositoryProvider);
    if (repo == null) return;
    try {
      await repo.removeFriendship(friendship.id);
      await refreshAll(silent: true);
      state = state.copyWith(
        statusMessage: friendship.isAccepted
            ? 'Removed @${friendship.peerUsername} from friends.'
            : 'Removed request for @${friendship.peerUsername}.',
        clearError: true,
      );
      _scheduleStatusDismiss();
    } on PostgrestException catch (e) {
      state = state.copyWith(errorMessage: e.message);
    } catch (e) {
      state = state.copyWith(errorMessage: 'Could not update friendship: $e');
    }
  }

  void _scheduleStatusDismiss() {
    _statusDismissTimer?.cancel();
    _statusDismissTimer = Timer(_statusDismissDuration, () {
      _statusDismissTimer = null;
      state = state.copyWith(clearStatus: true);
    });
  }

  Future<void> _fetchWind(FlightRecord flight) async {
    final mid = GreatCircle.interpolate(flight.origin, flight.destination, 0.5);
    final bearing = GreatCircle.bearingDegrees(flight.origin, flight.destination);
    final wind = await ref.read(weatherWindServiceProvider).fetchWindForFlight(
          latitude: mid.latitude,
          longitude: mid.longitude,
          flightBearingDegrees: bearing,
        );
    if (wind != null) {
      state = state.copyWith(
        windByFlightId: {...state.windByFlightId, flight.id: wind},
      );
    }
  }
}

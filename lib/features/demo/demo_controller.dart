import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../crypto/e2ee_service.dart';
import '../../geo/great_circle.dart';
import '../../geo/h3_location_service.dart';
import '../auth/auth_controller.dart';
import '../flights/flight_models.dart';
import '../flights/loft_controller.dart';
import '../flights/weather_wind_service.dart';

class DemoState {
  const DemoState({
    this.isActive = false,
    this.myIdentity,
    this.pipIdentity,
    this.myLocation,
    this.pipLocation = const LatLng(35.6762, 139.6503), // Tokyo
    this.flights = const <FlightRecord>[],
    this.decryptedById = const <String, String>{},
    this.windByFlightId = const <String, WindCondition>{},
    required this.nowUtc,
    this.landingNotice,
    this.isSending = false,
  });

  final bool isActive;
  final E2eeIdentity? myIdentity;
  final E2eeIdentity? pipIdentity;
  final SnappedLocation? myLocation;
  final LatLng pipLocation;
  final List<FlightRecord> flights;
  final Map<String, String> decryptedById;
  final Map<String, WindCondition> windByFlightId;
  final DateTime nowUtc;
  final String? landingNotice;
  final bool isSending;

  static const String myUserId = 'demo-you';
  static const String pipUserId = 'demo-pip';

  PeerProfile get pipProfile => PeerProfile(
        id: pipUserId,
        username: 'pip_tokyo',
        publicKey: pipIdentity?.publicKeyBase64 ?? '',
        h3Cell: '892f5a36c13ffff',
      );

  List<FlightRecord> get activeFlights =>
      flights.where((f) => !f.isLandedAt(nowUtc)).toList(growable: false);

  DemoState copyWith({
    bool? isActive,
    E2eeIdentity? myIdentity,
    E2eeIdentity? pipIdentity,
    SnappedLocation? myLocation,
    LatLng? pipLocation,
    List<FlightRecord>? flights,
    Map<String, String>? decryptedById,
    Map<String, WindCondition>? windByFlightId,
    DateTime? nowUtc,
    String? landingNotice,
    bool clearNotice = false,
    bool? isSending,
  }) {
    return DemoState(
      isActive: isActive ?? this.isActive,
      myIdentity: myIdentity ?? this.myIdentity,
      pipIdentity: pipIdentity ?? this.pipIdentity,
      myLocation: myLocation ?? this.myLocation,
      pipLocation: pipLocation ?? this.pipLocation,
      flights: flights ?? this.flights,
      decryptedById: decryptedById ?? this.decryptedById,
      windByFlightId: windByFlightId ?? this.windByFlightId,
      nowUtc: nowUtc ?? this.nowUtc,
      landingNotice:
          clearNotice ? null : (landingNotice ?? this.landingNotice),
      isSending: isSending ?? this.isSending,
    );
  }
}

final demoControllerProvider =
    NotifierProvider<DemoController, DemoState>(DemoController.new);

class DemoController extends Notifier<DemoState> {
  static const Duration _demoFlightDuration = Duration(seconds: 10);

  Timer? _ticker;
  Timer? _botReplyTimer;
  int _counter = 0;
  final Set<String> _notifiedLandingIds = <String>{};
  final Map<String, EncryptedPayload> _demoSealedInbox =
      <String, EncryptedPayload>{};

  static const List<String> _pipReplies = [
    'Just landed in Tokyo! Your note arrived safely in my loft.',
    'Got your encrypted letter — the crosswind over the Pacific looked wild!',
    'Feather-light delivery! Try tapping the map to watch the return arc.',
  ];

  @override
  DemoState build() {
    ref.onDispose(_stopTimers);
    return DemoState(nowUtc: DateTime.now().toUtc());
  }

  void _stopTimers() {
    _ticker?.cancel();
    _ticker = null;
    _botReplyTimer?.cancel();
    _botReplyTimer = null;
  }

  Future<void> enterDemoMode() async {
    _stopTimers();
    _notifiedLandingIds.clear();
    _demoSealedInbox.clear();
    _counter = 0;

    final e2ee = ref.read(e2eeServiceProvider);
    final myId = await e2ee.generateIdentity();
    final pipId = await e2ee.generateIdentity();

    const defaultOrigin = LatLng(51.5072, -0.1276); // London
    final originCell = await _safeSnapOrFallback(defaultOrigin);
    final now = DateTime.now().toUtc();

    // Seed one landed welcome message encrypted with real X25519 + AES-GCM.
    final welcomeFlightId = 'demo-flight-${++_counter}';
    const welcomeText =
        'Welcome to Loftpost! Send me any note — in Demo Mode pigeons fly across continents in 10 seconds.';
    final encryptedWelcome = await e2ee.encryptMessage(
      plaintext: welcomeText,
      myKeyPair: pipId.keyPair,
      peerPublicKeyBase64: myId.publicKeyBase64,
    );
    final decryptedWelcome = await e2ee.decryptMessage(
      payload: encryptedWelcome,
      myKeyPair: myId.keyPair,
      peerPublicKeyBase64: pipId.publicKeyBase64,
    );

    final welcomeFlight = FlightRecord(
      id: welcomeFlightId,
      senderId: DemoState.pipUserId,
      recipientId: DemoState.myUserId,
      originLat: state.pipLocation.latitude,
      originLng: state.pipLocation.longitude,
      destLat: originCell.center.latitude,
      destLng: originCell.center.longitude,
      distanceMeters: GreatCircle.distanceMeters(
        state.pipLocation,
        originCell.center,
      ),
      sentAt: now.subtract(const Duration(seconds: 25)),
      deliverAt: now.subtract(const Duration(seconds: 5)),
    );
    _notifiedLandingIds.add(welcomeFlightId);

    state = DemoState(
      isActive: true,
      myIdentity: myId,
      pipIdentity: pipId,
      myLocation: originCell,
      flights: [welcomeFlight],
      decryptedById: {welcomeFlightId: decryptedWelcome},
      nowUtc: now,
    );

    _ticker = Timer.periodic(const Duration(milliseconds: 500), (_) => _tick());
    unawaited(_fetchWindForFlight(welcomeFlight));
  }

  void exitDemoMode() {
    _stopTimers();
    _notifiedLandingIds.clear();
    _demoSealedInbox.clear();
    state = DemoState(nowUtc: DateTime.now().toUtc());
  }

  void clearNotice() {
    state = state.copyWith(clearNotice: true);
  }

  Future<void> setDemoCity(CoarseCityPreset city) async {
    final snapped = await _safeSnapOrFallback(LatLng(city.lat, city.lng));
    state = state.copyWith(myLocation: snapped);
  }

  Future<SnappedLocation> _safeSnapOrFallback(LatLng point) async {
    try {
      return await ref.read(h3LocationServiceProvider).snapCoordinates(
            latitude: point.latitude,
            longitude: point.longitude,
          );
    } catch (_) {
      return SnappedLocation(
        h3Cell: '89195da4a8fffff',
        center: point,
      );
    }
  }

  Future<void> sendDemoMessage(String plaintext) async {
    final trimmed = plaintext.trim();
    final myId = state.myIdentity;
    final pipId = state.pipIdentity;
    final origin = state.myLocation?.center;
    if (trimmed.isEmpty || myId == null || pipId == null || origin == null) {
      return;
    }

    state = state.copyWith(isSending: true, clearNotice: true);

    final e2ee = ref.read(e2eeServiceProvider);
    // Encrypt client-side with real X25519 ECDH + AES-256-GCM
    final encrypted = await e2ee.encryptMessage(
      plaintext: trimmed,
      myKeyPair: myId.keyPair,
      peerPublicKeyBase64: pipId.publicKeyBase64,
    );

    final now = DateTime.now().toUtc();
    final flightId = 'demo-flight-${++_counter}';
    final flight = FlightRecord(
      id: flightId,
      senderId: DemoState.myUserId,
      recipientId: DemoState.pipUserId,
      originLat: origin.latitude,
      originLng: origin.longitude,
      destLat: state.pipLocation.latitude,
      destLng: state.pipLocation.longitude,
      distanceMeters: GreatCircle.distanceMeters(origin, state.pipLocation),
      sentAt: now,
      deliverAt: now.add(_demoFlightDuration),
    );

    // Sender keeps their own readable copy once encrypted
    final senderCopy = await e2ee.decryptMessage(
      payload: encrypted,
      myKeyPair: myId.keyPair,
      peerPublicKeyBase64: pipId.publicKeyBase64,
    );

    state = state.copyWith(
      flights: [flight, ...state.flights],
      decryptedById: {...state.decryptedById, flightId: senderCopy},
      nowUtc: now,
      isSending: false,
    );

    unawaited(_fetchWindForFlight(flight));

    // Once the user's pigeon lands (10s), Pip dispatches an encrypted reply back!
    _botReplyTimer?.cancel();
    _botReplyTimer = Timer(_demoFlightDuration + const Duration(seconds: 1), () {
      if (state.isActive) {
        unawaited(_dispatchPipReply());
      }
    });
  }

  Future<void> _dispatchPipReply() async {
    final myId = state.myIdentity;
    final pipId = state.pipIdentity;
    final dest = state.myLocation?.center;
    if (myId == null || pipId == null || dest == null) return;

    final e2ee = ref.read(e2eeServiceProvider);
    final replyText = _pipReplies[_counter % _pipReplies.length];
    final encrypted = await e2ee.encryptMessage(
      plaintext: replyText,
      myKeyPair: pipId.keyPair,
      peerPublicKeyBase64: myId.publicKeyBase64,
    );

    final now = DateTime.now().toUtc();
    final flightId = 'demo-flight-${++_counter}';
    _demoSealedInbox[flightId] = encrypted;

    final flight = FlightRecord(
      id: flightId,
      senderId: DemoState.pipUserId,
      recipientId: DemoState.myUserId,
      originLat: state.pipLocation.latitude,
      originLng: state.pipLocation.longitude,
      destLat: dest.latitude,
      destLng: dest.longitude,
      distanceMeters: GreatCircle.distanceMeters(state.pipLocation, dest),
      sentAt: now,
      deliverAt: now.add(_demoFlightDuration),
    );

    state = state.copyWith(
      flights: [flight, ...state.flights],
      nowUtc: now,
    );
    unawaited(_fetchWindForFlight(flight));
  }

  Future<void> _fetchWindForFlight(FlightRecord flight) async {
    final mid = GreatCircle.interpolate(flight.origin, flight.destination, 0.5);
    final bearing = GreatCircle.bearingDegrees(flight.origin, flight.destination);
    final wind = await ref.read(weatherWindServiceProvider).fetchWindForFlight(
          latitude: mid.latitude,
          longitude: mid.longitude,
          flightBearingDegrees: bearing,
        );
    if (wind != null && state.isActive) {
      state = state.copyWith(
        windByFlightId: {...state.windByFlightId, flight.id: wind},
      );
    }
  }

  void _tick() {
    final now = DateTime.now().toUtc();
    state = state.copyWith(nowUtc: now);

    for (final flight in state.flights) {
      if (flight.isLandedAt(now) && !_notifiedLandingIds.contains(flight.id)) {
        _notifiedLandingIds.add(flight.id);
        final sealed = _demoSealedInbox.remove(flight.id);
        if (sealed != null) {
          unawaited(_unsealIncomingDemoFlight(flight.id, sealed));
        } else {
          state = state.copyWith(
            landingNotice: 'Your pigeon landed in Tokyo!',
          );
        }
      }
    }
  }

  Future<void> _unsealIncomingDemoFlight(
    String flightId,
    EncryptedPayload payload,
  ) async {
    final myId = state.myIdentity;
    final pipId = state.pipIdentity;
    if (myId == null || pipId == null) return;

    final clear = await ref.read(e2eeServiceProvider).decryptMessage(
          payload: payload,
          myKeyPair: myId.keyPair,
          peerPublicKeyBase64: pipId.publicKeyBase64,
        );
    state = state.copyWith(
      decryptedById: {...state.decryptedById, flightId: clear},
      landingNotice: 'A pigeon from @pip_tokyo has landed!',
    );
  }
}

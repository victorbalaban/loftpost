import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:loftpost/crypto/e2ee_service.dart';
import 'package:loftpost/features/auth/auth_controller.dart';
import 'package:loftpost/features/auth/auth_models.dart';
import 'package:loftpost/features/flights/flight_models.dart';
import 'package:loftpost/features/flights/loft_controller.dart';
import 'package:loftpost/features/flights/loft_repository.dart';
import 'package:loftpost/geo/h3_location_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeAuthController extends AuthController {
  _FakeAuthController(this._initial);

  final AuthVaultState _initial;

  @override
  AuthVaultState build() => _initial;

  void unlock(E2eeIdentity identity) {
    state = state.copyWith(
      stage: VaultStage.unlocked,
      identity: identity,
    );
  }
}

class _FakeH3LocationService extends H3LocationService {
  _FakeH3LocationService({
    required this.permissionGranted,
    required this.gpsLocation,
  });

  final bool permissionGranted;
  final SnappedLocation gpsLocation;
  int acquireCalls = 0;

  @override
  Future<bool> hasLocationPermission() async => permissionGranted;

  @override
  Future<SnappedLocation> acquireCoarseSnappedLocation() async {
    acquireCalls++;
    return gpsLocation;
  }

  @override
  Future<SnappedLocation> snapCoordinates({
    required double latitude,
    required double longitude,
  }) async {
    return SnappedLocation(
      h3Cell: '8928308280fffff',
      center: LatLng(latitude, longitude),
      boundary: [LatLng(latitude, longitude)],
    );
  }

  @override
  Future<SnappedLocation?> fromH3Cell(String h3CellHex) async {
    if (h3CellHex.isEmpty) return null;
    return SnappedLocation(
      h3Cell: h3CellHex,
      center: const LatLng(35.6762, 139.6503),
      boundary: const [LatLng(35.6762, 139.6503)],
    );
  }
}

class _FakeRealtimeChannel implements RealtimeChannel {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeLoftRepository implements LoftRepository {
  String? savedH3Cell;

  @override
  Future<String?> fetchMyH3Cell(String userId) async => savedH3Cell;

  @override
  Future<void> syncH3Location({
    required String userId,
    required SnappedLocation snapped,
  }) async {
    savedH3Cell = snapped.h3Cell;
  }

  @override
  Future<List<PeerProfile>> fetchContacts({required String excludeUserId}) async =>
      const [];

  @override
  Future<List<FlightRecord>> fetchFlightsInProgress() async => const [];

  @override
  Future<List<MessageRow>> fetchUnlockedMessages() async => const [];

  @override
  RealtimeChannel subscribeFlightPings({
    required String myUserId,
    required void Function() onIncomingFlightPing,
  }) =>
      _FakeRealtimeChannel();

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  test('restores location after lock and unlock when set during session', () async {
    final identity = await E2eeService().generateIdentity();
    final fakeAuth = _FakeAuthController(
      AuthVaultState(
        stage: VaultStage.unlocked,
        userId: 'u-1',
        profile: UserProfile(
          id: 'u-1',
          username: 'alice',
          publicKey: identity.publicKeyBase64,
          h3Cell: null,
        ),
        identity: identity,
      ),
    );
    final fakeRepo = _FakeLoftRepository();
    final fakeH3 = _FakeH3LocationService(
      permissionGranted: false,
      gpsLocation: const SnappedLocation(
        h3Cell: '891fb466257ffff',
        center: LatLng(48.8566, 2.3522),
        boundary: [LatLng(48.8566, 2.3522)],
      ),
    );

    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(() => fakeAuth),
        loftRepositoryProvider.overrideWithValue(fakeRepo),
        h3LocationServiceProvider.overrideWithValue(fakeH3),
      ],
    );
    addTearDown(container.dispose);

    // Trigger initial build and keep provider active across lock/unlock
    container.listen(loftControllerProvider, (_, __) {});
    await Future<void>.delayed(const Duration(milliseconds: 20));

    // Set location via city preset
    await container
        .read(loftControllerProvider.notifier)
        .applyCityPreset(kFallbackCityPresets.first);
    expect(container.read(loftControllerProvider).myLocation?.h3Cell,
        '8928308280fffff');
    expect(container.read(authControllerProvider).profile?.h3Cell,
        '8928308280fffff');

    // Lock messages
    fakeAuth.lockVault();
    expect(container.read(loftControllerProvider).myLocation, isNull);

    // Unlock messages
    fakeAuth.unlock(identity);
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(container.read(loftControllerProvider).myLocation?.h3Cell,
        '8928308280fffff');
  });

  test('auto-updates location on unlock when permission is already granted',
      () async {
    final identity = await E2eeService().generateIdentity();
    final fakeAuth = _FakeAuthController(
      AuthVaultState(
        stage: VaultStage.locked,
        userId: 'u-1',
        profile: UserProfile(
          id: 'u-1',
          username: 'alice',
          publicKey: identity.publicKeyBase64,
          h3Cell: '8928308280fffff',
        ),
      ),
    );
    final fakeRepo = _FakeLoftRepository();
    const freshGps = SnappedLocation(
      h3Cell: '891fb466257ffff',
      center: LatLng(48.8566, 2.3522),
      boundary: [LatLng(48.8566, 2.3522)],
    );
    final fakeH3 = _FakeH3LocationService(
      permissionGranted: true,
      gpsLocation: freshGps,
    );

    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(() => fakeAuth),
        loftRepositoryProvider.overrideWithValue(fakeRepo),
        h3LocationServiceProvider.overrideWithValue(fakeH3),
      ],
    );
    addTearDown(container.dispose);

    container.listen(loftControllerProvider, (_, __) {});
    fakeAuth.unlock(identity);
    await Future<void>.delayed(const Duration(milliseconds: 30));

    expect(fakeH3.acquireCalls, 1);
    expect(container.read(loftControllerProvider).myLocation?.h3Cell,
        '891fb466257ffff');
    expect(fakeRepo.savedH3Cell, '891fb466257ffff');
  });
}

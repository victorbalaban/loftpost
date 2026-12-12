import 'package:geolocator/geolocator.dart';
import 'package:h3_flutter/h3_flutter.dart';
import 'package:latlong2/latlong.dart';

/// Privacy-preserving location snapped to an Uber H3 Resolution 9 cell (~200m radius).
///
/// Exact GPS coordinates never leave the client; only [h3Cell] and [center] are
/// synced to Supabase `profiles`.
class SnappedLocation {
  const SnappedLocation({
    required this.h3Cell,
    required this.center,
    this.boundary = const <LatLng>[],
  });

  final String h3Cell;
  final LatLng center;
  final List<LatLng> boundary;

  String get postGisWkt =>
      'SRID=4326;POINT(${center.longitude} ${center.latitude})';
}

class CoarseCityPreset {
  const CoarseCityPreset({
    required this.name,
    required this.lat,
    required this.lng,
  });

  final String name;
  final double lat;
  final double lng;
}

const List<CoarseCityPreset> kFallbackCityPresets = [
  CoarseCityPreset(name: 'London, UK', lat: 51.5072, lng: -0.1276),
  CoarseCityPreset(name: 'Paris, FR', lat: 48.8566, lng: 2.3522),
  CoarseCityPreset(name: 'Berlin, DE', lat: 52.5200, lng: 13.4050),
  CoarseCityPreset(name: 'New York, US', lat: 40.7128, lng: -74.0060),
  CoarseCityPreset(name: 'Tokyo, JP', lat: 35.6762, lng: 139.6503),
  CoarseCityPreset(name: 'Sydney, AU', lat: -33.8688, lng: 151.2093),
];

/// Client-side H3 Resolution 9 snapping and foreground-only coarse location reader.
class H3LocationService {
  H3LocationService({H3? h3Override}) : _h3Override = h3Override;

  static const int h3Resolution = 9;

  final H3? _h3Override;
  H3? _h3;

  Future<H3> _getH3() async {
    if (_h3Override != null) return _h3Override;
    return _h3 ??= await const H3Factory().load(
      libraryUrl: 'vendor/h3-js.umd.js',
    );
  }

  /// Snaps raw [latitude] and [longitude] locally into an H3 Resolution 9 cell
  /// and discards the raw input coordinates.
  Future<SnappedLocation> snapCoordinates({
    required double latitude,
    required double longitude,
  }) async {
    final h3 = await _getH3();
    final cellIndex = h3.geoToCell(
      GeoCoord(lon: longitude, lat: latitude),
      h3Resolution,
    );
    final centerGeo = h3.cellToGeo(cellIndex);
    final boundaryGeo = h3.cellToBoundary(cellIndex);

    return SnappedLocation(
      h3Cell: cellIndex.toRadixString(16),
      center: LatLng(centerGeo.lat, centerGeo.lon),
      boundary: boundaryGeo
          .map((coord) => LatLng(coord.lat, coord.lon))
          .toList(growable: false),
    );
  }

  /// Reconstructs the H3 cell center and boundary polygon from a stored [h3Cell] hex ID.
  Future<SnappedLocation?> fromH3Cell(String h3CellHex) async {
    final trimmed = h3CellHex.trim();
    if (trimmed.isEmpty) return null;
    final h3 = await _getH3();
    final index = BigInt.tryParse(trimmed, radix: 16);
    if (index == null || !h3.isValidCell(index)) return null;

    final centerGeo = h3.cellToGeo(index);
    final boundaryGeo = h3.cellToBoundary(index);
    return SnappedLocation(
      h3Cell: trimmed,
      center: LatLng(centerGeo.lat, centerGeo.lon),
      boundary: boundaryGeo
          .map((coord) => LatLng(coord.lat, coord.lon))
          .toList(growable: false),
    );
  }

  /// Returns true if location services are enabled and foreground permission
  /// is already granted (without triggering a permission prompt).
  Future<bool> hasLocationPermission() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return false;
      final permission = await Geolocator.checkPermission();
      return permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always;
    } catch (_) {
      return false;
    }
  }

  /// Requests foreground coarse device location once and immediately snaps it
  /// to H3 Resolution 9 before returning.
  Future<SnappedLocation> acquireCoarseSnappedLocation() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw StateError(
        'Location services are disabled. Enable location or pick a city preset.',
      );
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw StateError(
        'Location permission denied. Allow coarse location or pick a city preset.',
      );
    }

    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.low,
        timeLimit: Duration(seconds: 12),
      ),
    );

    return snapCoordinates(
      latitude: position.latitude,
      longitude: position.longitude,
    );
  }
}

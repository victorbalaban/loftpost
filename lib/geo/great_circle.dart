import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

/// Spherical great-circle interpolation and bearing utilities for pigeon flight paths.
class GreatCircle {
  const GreatCircle._();

  static const double _earthRadiusMeters = 6371008.8;

  static double _degToRad(double deg) => deg * math.pi / 180.0;
  static double _radToDeg(double rad) => rad * 180.0 / math.pi;

  /// Computes great-circle distance in meters using the haversine formula.
  static double distanceMeters(LatLng a, LatLng b) {
    final lat1 = _degToRad(a.latitude);
    final lon1 = _degToRad(a.longitude);
    final lat2 = _degToRad(b.latitude);
    final lon2 = _degToRad(b.longitude);

    final dLat = lat2 - lat1;
    final dLon = lon2 - lon1;

    final h = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1) *
            math.cos(lat2) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(h), math.sqrt(math.max(0.0, 1.0 - h)));
    return _earthRadiusMeters * c;
  }

  /// Interpolates a point along the great-circle arc from [start] to [end]
  /// for normalized progress [t] in `[0.0, 1.0]`.
  static LatLng interpolate(LatLng start, LatLng end, double t) {
    final clamped = t.clamp(0.0, 1.0);
    if (clamped <= 0.0) return start;
    if (clamped >= 1.0) return end;

    final lat1 = _degToRad(start.latitude);
    final lon1 = _degToRad(start.longitude);
    final lat2 = _degToRad(end.latitude);
    final lon2 = _degToRad(end.longitude);

    final cosLat1 = math.cos(lat1);
    final sinLat1 = math.sin(lat1);
    final cosLat2 = math.cos(lat2);
    final sinLat2 = math.sin(lat2);

    final x1 = cosLat1 * math.cos(lon1);
    final y1 = cosLat1 * math.sin(lon1);
    final z1 = sinLat1;

    final x2 = cosLat2 * math.cos(lon2);
    final y2 = cosLat2 * math.sin(lon2);
    final z2 = sinLat2;

    final dot = (x1 * x2 + y1 * y2 + z1 * z2).clamp(-1.0, 1.0);
    final omega = math.acos(dot);

    if (omega < 1e-7) {
      // Nearly identical points: linear fallback avoids 0/0.
      return LatLng(
        start.latitude + (end.latitude - start.latitude) * clamped,
        start.longitude + (end.longitude - start.longitude) * clamped,
      );
    }

    final sinOmega = math.sin(omega);
    final a = math.sin((1.0 - clamped) * omega) / sinOmega;
    final b = math.sin(clamped * omega) / sinOmega;

    final x = a * x1 + b * x2;
    final y = a * y1 + b * y2;
    final z = a * z1 + b * z2;

    final lat = math.atan2(z, math.sqrt(x * x + y * y));
    final lon = math.atan2(y, x);
    return LatLng(_radToDeg(lat), _radToDeg(lon));
  }

  /// Generates [segments] + 1 points along the great-circle path between [start] and [end].
  static List<LatLng> buildArc(
    LatLng start,
    LatLng end, {
    int segments = 48,
  }) {
    if (segments < 1) return [start, end];
    return List<LatLng>.generate(
      segments + 1,
      (i) => interpolate(start, end, i / segments),
      growable: false,
    );
  }

  /// Initial forward azimuth (bearing) in degrees `[0, 360)` from [from] to [to].
  static double bearingDegrees(LatLng from, LatLng to) {
    final lat1 = _degToRad(from.latitude);
    final lat2 = _degToRad(to.latitude);
    final dLon = _degToRad(to.longitude - from.longitude);

    final y = math.sin(dLon) * math.cos(lat2);
    final x = math.cos(lat1) * math.sin(lat2) -
        math.sin(lat1) * math.cos(lat2) * math.cos(dLon);
    final bearing = _radToDeg(math.atan2(y, x));
    return (bearing + 360.0) % 360.0;
  }
}

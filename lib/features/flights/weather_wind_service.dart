import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

class WindCondition {
  const WindCondition({
    required this.speedKmh,
    required this.directionDegrees,
    required this.tailwindDeltaPercent,
    required this.summary,
  });

  final double speedKmh;
  final double directionDegrees;
  final int tailwindDeltaPercent;
  final String summary;
}

/// Fetches real-world surface wind data from the free, keyless Open-Meteo API
/// to enrich pigeon flights with headwind/tailwind flavor.
class WeatherWindService {
  WeatherWindService({http.Client? client})
      : _client = client ?? http.Client();

  final http.Client _client;

  Future<WindCondition?> fetchWindForFlight({
    required double latitude,
    required double longitude,
    required double flightBearingDegrees,
  }) async {
    final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': latitude.toStringAsFixed(3),
      'longitude': longitude.toStringAsFixed(3),
      'current': 'wind_speed_10m,wind_direction_10m',
    });

    try {
      final res = await _client.get(uri).timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return null;

      final json = jsonDecode(res.body) as Map<String, dynamic>;
      final current = json['current'] as Map<String, dynamic>?;
      if (current == null) return null;

      final speed = (current['wind_speed_10m'] as num?)?.toDouble();
      final windFromDeg = (current['wind_direction_10m'] as num?)?.toDouble();
      if (speed == null || windFromDeg == null) return null;

      return evaluateWind(
        windSpeedKmh: speed,
        windFromDegrees: windFromDeg,
        flightBearingDegrees: flightBearingDegrees,
      );
    } catch (_) {
      return null;
    }
  }

  /// Evaluates wind speed and direction (meteorological "blowing from") relative
  /// to the pigeon's travel bearing.
  static WindCondition evaluateWind({
    required double windSpeedKmh,
    required double windFromDegrees,
    required double flightBearingDegrees,
  }) {
    // Wind blowing *towards* (windFrom + 180) aligned with flightBearing = tailwind.
    final windTowardsDeg = (windFromDegrees + 180.0) % 360.0;
    final angleRad = (flightBearingDegrees - windTowardsDeg) * math.pi / 180.0;
    final alignment = math.cos(angleRad); // +1 tailwind, -1 headwind

    // Map +/- 40 km/h wind to roughly +/- 15% speed flavor
    final rawDelta = (alignment * (windSpeedKmh / 40.0) * 15.0).round();
    final delta = rawDelta.clamp(-15, 15);
    final speedLabel = '${windSpeedKmh.round()} km/h';

    final String summary;
    if (delta >= 4) {
      summary = '$speedLabel tailwind (+$delta% lift)';
    } else if (delta <= -4) {
      summary = '$speedLabel headwind ($delta% drag)';
    } else {
      summary = '$speedLabel crosswind (steady wings)';
    }

    return WindCondition(
      speedKmh: windSpeedKmh,
      directionDegrees: windFromDegrees,
      tailwindDeltaPercent: delta,
      summary: summary,
    );
  }
}

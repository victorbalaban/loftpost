import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:loftpost/features/demo/demo_controller.dart';
import 'package:loftpost/features/flights/flight_gamification.dart';
import 'package:loftpost/features/flights/flight_models.dart';
import 'package:loftpost/features/flights/loft_controller.dart';
import 'package:loftpost/features/flights/weather_wind_service.dart';

void main() {
  group('WeatherWindService (Open-Meteo)', () {
    test('evaluates tailwind and headwind accurately', () {
      // Wind blowing FROM 180 deg (south) -> blows NORTH (0 deg).
      // Pigeon flying NORTH (0 deg) gets a tailwind.
      final tailwind = WeatherWindService.evaluateWind(
        windSpeedKmh: 28,
        windFromDegrees: 180,
        flightBearingDegrees: 0,
      );
      expect(tailwind.tailwindDeltaPercent, greaterThan(4));
      expect(tailwind.summary, contains('tailwind'));

      // Pigeon flying SOUTH (180 deg) against north-bound wind gets a headwind.
      final headwind = WeatherWindService.evaluateWind(
        windSpeedKmh: 28,
        windFromDegrees: 180,
        flightBearingDegrees: 180,
      );
      expect(headwind.tailwindDeltaPercent, lessThan(-4));
      expect(headwind.summary, contains('headwind'));
    });

    test('parses Open-Meteo JSON response cleanly', () async {
      final mockClient = MockClient((request) async {
        expect(request.url.host, 'api.open-meteo.com');
        return http.Response(
          jsonEncode({
            'current': {
              'wind_speed_10m': 24.0,
              'wind_direction_10m': 270.0,
            },
          }),
          200,
        );
      });

      final service = WeatherWindService(client: mockClient);
      final wind = await service.fetchWindForFlight(
        latitude: 51.5,
        longitude: -0.1,
        flightBearingDegrees: 90, // flying east with wind from west (270)
      );

      expect(wind, isNotNull);
      expect(wind!.tailwindDeltaPercent, greaterThan(0));
      expect(wind.summary, contains('tailwind'));
    });
  });

  group('FlightStats & FlightStatusFlavor', () {
    test('computes totals, rank, and deterministic mid-flight flavor', () {
      final now = DateTime.utc(2026, 12, 12, 12, 0);
      final flights = [
        FlightRecord(
          id: 'f1',
          senderId: 'a',
          recipientId: 'b',
          originLat: 51.5,
          originLng: -0.1,
          destLat: 35.6,
          destLng: 139.6,
          distanceMeters: 9560000,
          sentAt: now.subtract(const Duration(seconds: 20)),
          deliverAt: now.subtract(const Duration(seconds: 5)),
        ),
        FlightRecord(
          id: 'f2',
          senderId: 'b',
          recipientId: 'a',
          originLat: 35.6,
          originLng: 139.6,
          destLat: 51.5,
          destLng: -0.1,
          distanceMeters: 9560000,
          sentAt: now.subtract(const Duration(seconds: 5)),
          deliverAt: now.add(const Duration(seconds: 5)),
        ),
      ];

      final stats = FlightStats.fromFlights(flights, now);
      expect(stats.totalFlights, 2);
      expect(stats.landedFlights, 1);
      expect(stats.totalKm, closeTo(19120, 1));
      expect(stats.rankTitle, 'Globe-Trotter Flock');

      expect(
        FlightStatusFlavor.describe(flightId: 'f1', progress: 1.0, landed: true),
        'Safely perched',
      );
      expect(
        FlightStatusFlavor.describe(
          flightId: 'f2',
          progress: 0.55,
          landed: false,
        ),
        isNotEmpty,
      );
    });
  });

  group('DemoController', () {
    test('launches 10s encrypted demo flight and cleans up on exit', () async {
      final offlineWeather = WeatherWindService(
        client: MockClient((_) async => http.Response('offline', 503)),
      );
      final container = ProviderContainer(
        overrides: [
          weatherWindServiceProvider.overrideWithValue(offlineWeather),
        ],
      );
      addTearDown(container.dispose);

      final ctrl = container.read(demoControllerProvider.notifier);
      await ctrl.enterDemoMode();

      var state = container.read(demoControllerProvider);
      expect(state.isActive, isTrue);
      expect(state.flights.length, 1);
      expect(state.decryptedById.values.first, contains('Welcome to Loftpost'));

      await ctrl.sendDemoMessage('Hello Tokyo from London!');
      state = container.read(demoControllerProvider);
      expect(state.flights.length, 2);
      expect(state.activeFlights.length, 1);
      expect(state.decryptedById[state.flights.first.id],
          'Hello Tokyo from London!');

      ctrl.exitDemoMode();
      state = container.read(demoControllerProvider);
      expect(state.isActive, isFalse);
      expect(state.flights, isEmpty);
    });
  });
}

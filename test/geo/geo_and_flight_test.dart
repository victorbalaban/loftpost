import 'package:flutter_test/flutter_test.dart';
import 'package:h3_flutter/h3_flutter.dart';
import 'package:latlong2/latlong.dart';
import 'package:loftpost/features/flights/flight_models.dart';
import 'package:loftpost/geo/great_circle.dart';
import 'package:loftpost/geo/h3_location_service.dart';

class _FakeH3 implements H3 {
  final BigInt _cell = BigInt.parse('891fb466257ffff', radix: 16);

  @override
  H3Index geoToCell(GeoCoord geoCoord, int resolution) {
    expect(resolution, 9);
    return _cell;
  }

  @override
  GeoCoord cellToGeo(H3Index h3Index) {
    return const GeoCoord(lon: 2.3522, lat: 48.8566);
  }

  @override
  List<GeoCoord> cellToBoundary(H3Index h3Index) {
    return const [
      GeoCoord(lon: 2.350, lat: 48.857),
      GeoCoord(lon: 2.354, lat: 48.857),
      GeoCoord(lon: 2.355, lat: 48.856),
      GeoCoord(lon: 2.354, lat: 48.855),
      GeoCoord(lon: 2.350, lat: 48.855),
      GeoCoord(lon: 2.349, lat: 48.856),
    ];
  }

  @override
  bool isValidCell(H3Index h3Index) => h3Index == _cell;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('GreatCircle math', () {
    const london = LatLng(51.5072, -0.1276);
    const paris = LatLng(48.8566, 2.3522);

    test('computes realistic haversine distance London -> Paris', () {
      final meters = GreatCircle.distanceMeters(london, paris);
      expect(meters, greaterThan(340000));
      expect(meters, lessThan(348000));
      expect(GreatCircle.distanceMeters(london, london), closeTo(0.0, 0.001));
    });

    test('interpolates great-circle arc endpoints and midpoint without NaN', () {
      final start = GreatCircle.interpolate(london, paris, 0.0);
      final end = GreatCircle.interpolate(london, paris, 1.0);
      final mid = GreatCircle.interpolate(london, paris, 0.5);

      expect(start.latitude, closeTo(london.latitude, 1e-6));
      expect(end.latitude, closeTo(paris.latitude, 1e-6));
      expect(mid.latitude, inInclusiveRange(49.5, 51.0));
      expect(mid.longitude, inInclusiveRange(0.5, 2.0));

      final same = GreatCircle.interpolate(london, london, 0.5);
      expect(same.latitude.isNaN, isFalse);
      expect(same.latitude, closeTo(london.latitude, 1e-6));

      final arc = GreatCircle.buildArc(london, paris, segments: 24);
      expect(arc.length, 25);
    });

    test('computes forward azimuth bearing', () {
      final bearing = GreatCircle.bearingDegrees(london, paris);
      expect(bearing, inInclusiveRange(140.0, 155.0));

      final east = GreatCircle.bearingDegrees(
        const LatLng(0, 0),
        const LatLng(0, 10),
      );
      expect(east, closeTo(90.0, 0.1));
    });
  });

  group('H3LocationService & FlightRecord', () {
    test('snaps raw coordinates to H3 Resolution 9 and discards raw point', () async {
      final service = H3LocationService(h3Override: _FakeH3());
      final snapped = await service.snapCoordinates(
        latitude: 48.8566123,
        longitude: 2.3522456,
      );

      expect(snapped.h3Cell, '891fb466257ffff');
      expect(snapped.boundary.length, 6);
      expect(snapped.center.latitude, closeTo(48.8566, 1e-6));
      expect(snapped.center.longitude, closeTo(2.3522, 1e-6));
      expect(snapped.postGisWkt, startsWith('SRID=4326;POINT(2.3522'));

      final restored = await service.fromH3Cell('891fb466257ffff');
      expect(restored?.h3Cell, '891fb466257ffff');
    });

    test('FlightRecord tracks progress, ETA, and landing accurately', () {
      final sent = DateTime.utc(2026, 12, 12, 10, 0, 0);
      final deliver = DateTime.utc(2026, 12, 12, 10, 1, 0);
      final flight = FlightRecord(
        id: 'f-1',
        senderId: 'u-1',
        recipientId: 'u-2',
        originLat: 51.5072,
        originLng: -0.1276,
        destLat: 48.8566,
        destLng: 2.3522,
        distanceMeters: 343500,
        sentAt: sent,
        deliverAt: deliver,
      );

      final midTime = sent.add(const Duration(seconds: 30));
      expect(flight.isLandedAt(midTime), isFalse);
      expect(flight.progressAt(midTime), closeTo(0.5, 0.001));
      expect(flight.remainingAt(midTime).inSeconds, 30);

      expect(flight.isLandedAt(deliver), isTrue);
      expect(flight.progressAt(deliver), 1.0);
      expect(flight.remainingAt(deliver), Duration.zero);
    });
  });
}

import 'flight_models.dart';

class FlightStats {
  const FlightStats({
    required this.totalFlights,
    required this.landedFlights,
    required this.totalKm,
    required this.longestKm,
    required this.rankTitle,
    required this.rankTierIndex,
    required this.currentTierMinKm,
    this.nextRankTitle,
    this.nextRankKm,
  });

  final int totalFlights;
  final int landedFlights;
  final double totalKm;
  final double longestKm;
  final String rankTitle;
  final int rankTierIndex;
  final double currentTierMinKm;
  final String? nextRankTitle;
  final double? nextRankKm;

  bool get isMaxRank => nextRankTitle == null || nextRankKm == null;

  /// Normalized progress [0.0, 1.0] within the current rank tier.
  double get progressToNextRank {
    if (isMaxRank) return 1.0;
    final span = nextRankKm! - currentTierMinKm;
    if (span <= 0) return 1.0;
    return ((totalKm - currentTierMinKm) / span).clamp(0.0, 1.0);
  }

  double get kmToNextRank {
    if (isMaxRank) return 0.0;
    final remaining = nextRankKm! - totalKm;
    return remaining > 0 ? remaining : 0.0;
  }

  factory FlightStats.fromFlights(List<FlightRecord> flights, DateTime nowUtc) {
    var totalMeters = 0.0;
    var longestMeters = 0.0;
    var landed = 0;

    for (final f in flights) {
      totalMeters += f.distanceMeters;
      if (f.distanceMeters > longestMeters) {
        longestMeters = f.distanceMeters;
      }
      if (f.isLandedAt(nowUtc)) {
        landed++;
      }
    }

    final totalKm = totalMeters / 1000.0;
    final longestKm = longestMeters / 1000.0;

    final String rank;
    final int tierIndex;
    final double currentMinKm;
    final String? nextRank;
    final double? nextKm;

    if (totalKm >= 10000) {
      rank = 'Globe-Trotter Flock';
      tierIndex = 4;
      currentMinKm = 10000;
      nextRank = null;
      nextKm = null;
    } else if (totalKm >= 2000) {
      rank = 'Long-Haul Courier';
      tierIndex = 3;
      currentMinKm = 2000;
      nextRank = 'Globe-Trotter Flock';
      nextKm = 10000;
    } else if (totalKm >= 250) {
      rank = 'Skyline Navigator';
      tierIndex = 2;
      currentMinKm = 250;
      nextRank = 'Long-Haul Courier';
      nextKm = 2000;
    } else if (flights.isNotEmpty) {
      rank = 'Rooftop Flyer';
      tierIndex = 1;
      currentMinKm = 0;
      nextRank = 'Skyline Navigator';
      nextKm = 250;
    } else {
      rank = 'Fresh Loft';
      tierIndex = 0;
      currentMinKm = 0;
      nextRank = 'Skyline Navigator';
      nextKm = 250;
    }

    return FlightStats(
      totalFlights: flights.length,
      landedFlights: landed,
      totalKm: totalKm,
      longestKm: longestKm,
      rankTitle: rank,
      rankTierIndex: tierIndex,
      currentTierMinKm: currentMinKm,
      nextRankTitle: nextRank,
      nextRankKm: nextKm,
    );
  }
}

/// Deterministic, whimsical mid-flight pigeon status messages.
class FlightStatusFlavor {
  const FlightStatusFlavor._();

  static String describe({
    required String flightId,
    required double progress,
    required bool landed,
  }) {
    if (landed) return 'Safely perched';
    final variant = flightId.hashCode.abs() % 2;

    if (progress < 0.18) {
      return variant == 0
          ? 'Taking off from the rooftop'
          : 'Circling once to find true north';
    }
    if (progress < 0.45) {
      return variant == 0
          ? 'Caught a smooth tailwind'
          : 'Gliding above the rooftops';
    }
    if (progress < 0.72) {
      return variant == 0
          ? 'Resting on a park statue'
          : 'Cruising high above the clouds';
    }
    if (progress < 0.92) {
      return variant == 0
          ? 'Spotted the destination skyline'
          : 'Tucking wings for final approach';
    }
    return 'Circling the window ledge';
  }
}

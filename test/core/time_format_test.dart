import 'package:flutter_test/flutter_test.dart';
import 'package:loftpost/core/time_format.dart';

void main() {
  group('EuTimeFormat', () {
    test('formats time in 24-hour HH:mm format', () {
      expect(EuTimeFormat.formatTime(DateTime(2026, 12, 12, 9, 5)), '09:05');
      expect(EuTimeFormat.formatTime(DateTime(2026, 12, 12, 14, 30)), '14:30');
      expect(EuTimeFormat.formatTime(DateTime(2026, 12, 12, 0, 0)), '00:00');
    });

    test('formats date in dd.MM.yyyy format', () {
      expect(
        EuTimeFormat.formatDate(DateTime(2026, 3, 7, 14, 5)),
        '07.03.2026',
      );
      expect(
        EuTimeFormat.formatDateTime(DateTime(2026, 12, 12, 14, 5)),
        '12.12.2026 14:05',
      );
    });

    test('formats contextual timestamp as HH:mm today and dd.MM.yyyy HH:mm otherwise', () {
      final now = DateTime(2026, 12, 12, 18, 0);
      expect(
        EuTimeFormat.formatContextualTimestamp(
          DateTime(2026, 12, 12, 9, 5),
          now: now,
        ),
        '09:05',
      );
      expect(
        EuTimeFormat.formatContextualTimestamp(
          DateTime(2026, 12, 11, 21, 45),
          now: now,
        ),
        '11.12.2026 21:45',
      );
    });

    test('formats durations cleanly across seconds, minutes, hours, and days', () {
      expect(EuTimeFormat.formatDuration(Duration.zero), '0s');
      expect(EuTimeFormat.formatDuration(const Duration(seconds: -5)), '0s');
      expect(EuTimeFormat.formatDuration(const Duration(seconds: 42)), '42s');
      expect(
        EuTimeFormat.formatDuration(const Duration(minutes: 4, seconds: 5)),
        '4m 05s',
      );
      expect(
        EuTimeFormat.formatDuration(const Duration(hours: 2, minutes: 5)),
        '2h 05m',
      );
      expect(
        EuTimeFormat.formatDuration(const Duration(days: 1, hours: 3)),
        '1d 03h',
      );
    });
  });
}

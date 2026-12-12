/// European (24-hour, DD.MM.YYYY) date/time and flight duration formatters
/// for UI display.
abstract final class EuTimeFormat {
  /// Formats [dateTime] in local 24-hour `HH:mm` format (e.g. `14:05`).
  static String formatTime(DateTime dateTime) {
    final local = dateTime.toLocal();
    return '${_twoDigits(local.hour)}:${_twoDigits(local.minute)}';
  }

  /// Formats [dateTime] in local European `dd.MM.yyyy` format (e.g. `12.12.2026`).
  static String formatDate(DateTime dateTime) {
    final local = dateTime.toLocal();
    return '${_twoDigits(local.day)}.${_twoDigits(local.month)}.${local.year}';
  }

  /// Formats [dateTime] in local European `dd.MM.yyyy HH:mm` format.
  static String formatDateTime(DateTime dateTime) {
    return '${formatDate(dateTime)} ${formatTime(dateTime)}';
  }

  /// Formats [dateTime] as `HH:mm` when it falls on the same local calendar day
  /// as [now], or `dd.MM.yyyy HH:mm` otherwise.
  static String formatContextualTimestamp(
    DateTime dateTime, {
    DateTime? now,
  }) {
    final local = dateTime.toLocal();
    final ref = (now ?? DateTime.now()).toLocal();
    final isSameDay = local.year == ref.year &&
        local.month == ref.month &&
        local.day == ref.day;
    if (isSameDay) {
      return formatTime(local);
    }
    return formatDateTime(local);
  }

  /// Formats a positive flight [duration] concisely (e.g. `45s`, `12m 05s`,
  /// `2h 15m`, `1d 04h`).
  static String formatDuration(Duration duration) {
    if (duration <= Duration.zero) return '0s';
    final totalSecs = duration.inSeconds;
    final days = totalSecs ~/ 86400;
    final hours = (totalSecs % 86400) ~/ 3600;
    final mins = (totalSecs % 3600) ~/ 60;
    final secs = totalSecs % 60;

    if (days > 0) return '${days}d ${_twoDigits(hours)}h';
    if (hours > 0) return '${hours}h ${_twoDigits(mins)}m';
    if (mins > 0) return '${mins}m ${_twoDigits(secs)}s';
    return '${secs}s';
  }

  static String _twoDigits(int value) => value.toString().padLeft(2, '0');
}

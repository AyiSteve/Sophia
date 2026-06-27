/// Purpose: One home for the date/time string formats used across Sophie's UI
/// and services, so the same `padLeft(2,'0')` logic isn't re-implemented in
/// every screen. Exposed as a [DateTime] extension — call `someDate.ymd` etc.
/// Responsibilities: pure, locale-independent formatting helpers. No I/O.
/// Dependencies: none.
library;

/// Zero-pads [n] to at least two digits (e.g. 5 → "05"). Shared by every
/// formatter below; kept private so callers use the named formats instead.
String _two(int n) => n.toString().padLeft(2, '0');

/// Reusable display formats for a [DateTime]. Centralizing them keeps the app's
/// dates consistent and makes a future locale/i18n swap a one-file change.
extension DateFormatting on DateTime {
  /// Calendar date, sortable: `2026-06-26`. Also used as Firestore day-bucket ids.
  String get ymd => '${year.toString().padLeft(4, '0')}-${_two(month)}-${_two(day)}';

  /// Clock time, hours and minutes: `14:05`.
  String get hm => '${_two(hour)}:${_two(minute)}';

  /// Clock time with seconds: `14:05:09`.
  String get hms => '${_two(hour)}:${_two(minute)}:${_two(second)}';

  /// Date and time together: `2026-06-26 14:05`.
  String get ymdHm => '$ymd $hm';

  /// Friendly, human-readable date: `Fri, Jun 26`.
  String get mediumDate {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${days[weekday - 1]}, ${months[month - 1]} $day';
  }
}

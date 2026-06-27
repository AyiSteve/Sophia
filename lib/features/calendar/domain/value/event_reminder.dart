/// Purpose: Notification (popup reminder) presets matching Google Calendar.
/// Responsibilities: Map a friendly label ↔ minutes-before-start.
/// Dependencies: none (pure Dart).
library;

enum EventReminderOption {
  none('No notification', null),
  atTime('At time of event', 0),
  min5('5 minutes before', 5),
  min10('10 minutes before', 10),
  min30('30 minutes before', 30),
  hour1('1 hour before', 60),
  day1('1 day before', 1440);

  const EventReminderOption(this.label, this.minutes);

  final String label;
  final int? minutes;

  /// Resolve a minutes value back to the closest preset (defaults to [none]).
  static EventReminderOption fromMinutes(int? minutes) {
    if (minutes == null) return none;
    for (final value in values) {
      if (value.minutes == minutes) return value;
    }
    return none;
  }
}

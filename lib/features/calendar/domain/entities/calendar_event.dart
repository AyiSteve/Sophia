/// Purpose: Sophie's calendar event model, decoupled from the googleapis DTO.
/// Responsibilities: Hold the event fields the app renders and edits.
/// Dependencies: none (pure Dart).
library;

class CalendarEvent {
  const CalendarEvent({
    required this.id,
    required this.title,
    required this.start,
    required this.end,
    this.allDay = false,
    this.location,
    this.description,
    this.attendees = const [],
    this.reminderMinutes,
    this.recurrenceRule,
  });

  final String id;
  final String title;
  final DateTime start;
  final DateTime end;
  final bool allDay;
  final String? location;
  final String? description;

  /// Guest email addresses.
  final List<String> attendees;

  /// Popup reminder, in minutes before start. Null = no custom reminder.
  final int? reminderMinutes;

  /// RRULE string (e.g. 'RRULE:FREQ=WEEKLY'); null = does not repeat.
  final String? recurrenceRule;
}

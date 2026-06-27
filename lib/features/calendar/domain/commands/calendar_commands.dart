/// Purpose: Serializable command objects for calendar mutations. Today the UI
/// builds these; later the AI layer maps natural language to the same objects.
/// Responsibilities: Carry validated intent for create/update operations.
/// Dependencies: none (pure Dart).
library;

class CreateEventCommand {
  const CreateEventCommand({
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

  final String title;
  final DateTime start;
  final DateTime end;
  final bool allDay;
  final String? location;
  final String? description;
  final List<String> attendees;
  final int? reminderMinutes;
  final String? recurrenceRule;

  Map<String, dynamic> toJson() => {
        'title': title,
        'start': start.toIso8601String(),
        'end': end.toIso8601String(),
        'allDay': allDay,
        'location': location,
        'description': description,
        'attendees': attendees,
        'reminderMinutes': reminderMinutes,
        'recurrenceRule': recurrenceRule,
      };
}

class UpdateEventCommand {
  const UpdateEventCommand({
    required this.eventId,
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

  final String eventId;
  final String title;
  final DateTime start;
  final DateTime end;
  final bool allDay;
  final String? location;
  final String? description;
  final List<String> attendees;
  final int? reminderMinutes;
  final String? recurrenceRule;

  Map<String, dynamic> toJson() => {
        'eventId': eventId,
        'title': title,
        'start': start.toIso8601String(),
        'end': end.toIso8601String(),
        'allDay': allDay,
        'location': location,
        'description': description,
        'attendees': attendees,
        'reminderMinutes': reminderMinutes,
        'recurrenceRule': recurrenceRule,
      };
}

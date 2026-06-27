/// Purpose: Concrete [CalendarService] delegating to [GoogleCalendarGateway].
/// Responsibilities: Apply app-level rules (defaults, validation) and keep the
/// gateway free of policy.
/// Dependencies: GoogleCalendarGateway (injected).
library;

import '../../../../core/result/failure.dart';
import '../../../../core/result/result.dart';
import '../domain/commands/calendar_commands.dart';
import '../domain/entities/calendar_event.dart';
import '../domain/services/calendar_service.dart';
import 'google_calendar_gateway.dart';

class CalendarServiceImpl implements CalendarService {
  CalendarServiceImpl(this._gateway);

  final GoogleCalendarGateway _gateway;

  @override
  Future<Result<List<CalendarEvent>>> upcomingEvents({int maxResults = 10}) {
    return _gateway.listUpcoming(maxResults.clamp(1, 50));
  }

  @override
  Future<Result<List<CalendarEvent>>> eventsInRange(
      DateTime start, DateTime end) {
    if (!end.isAfter(start)) {
      return Future.value(
          const Err(ValidationFailure('Range end must be after start.')));
    }
    return _gateway.listRange(start, end);
  }

  @override
  Future<Result<CalendarEvent>> createEvent(CreateEventCommand command) {
    if (command.title.trim().isEmpty) {
      return Future.value(
          const Err(ValidationFailure('Event title cannot be empty.')));
    }
    if (command.end.isBefore(command.start)) {
      return Future.value(
          const Err(ValidationFailure('Event end cannot be before its start.')));
    }
    return _gateway.insert(command);
  }

  @override
  Future<Result<CalendarEvent>> updateEvent(UpdateEventCommand command) {
    if (command.eventId.isEmpty) {
      return Future.value(const Err(ValidationFailure('Missing event id.')));
    }
    if (command.title.trim().isEmpty) {
      return Future.value(
          const Err(ValidationFailure('Event title cannot be empty.')));
    }
    if (command.end.isBefore(command.start)) {
      return Future.value(
          const Err(ValidationFailure('Event end cannot be before its start.')));
    }
    return _gateway.update(command);
  }

  @override
  Future<Result<void>> deleteEvent(String eventId) {
    if (eventId.isEmpty) {
      return Future.value(
          const Err(ValidationFailure('Missing event id.')));
    }
    return _gateway.delete(eventId);
  }
}

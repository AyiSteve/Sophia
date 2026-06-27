/// Purpose: AI-callable calendar façade. UI and (later) the AI layer call these.
/// Responsibilities: Define the calendar action surface (read + create + delete).
/// Dependencies: domain entity/commands + core Result. No googleapis types here.
library;

import '../../../../core/result/result.dart';
import '../commands/calendar_commands.dart';
import '../entities/calendar_event.dart';

abstract interface class CalendarService {
  /// Fetch the user's upcoming events from their primary calendar, soonest first.
  ///
  /// - Input: [maxResults] cap on events returned (default 10).
  /// - Output: [Success] with the events, or a typed failure.
  /// - Side effects: a network call to the Google Calendar API.
  Future<Result<List<CalendarEvent>>> upcomingEvents({int maxResults});

  /// Fetch all events whose start falls within [start]..[end] (inclusive of
  /// start, exclusive of end), soonest first.
  ///
  /// - Side effects: a network call to the Google Calendar API.
  Future<Result<List<CalendarEvent>>> eventsInRange(DateTime start, DateTime end);

  /// Create a new event on the primary calendar.
  ///
  /// - Input: a validated [CreateEventCommand].
  /// - Output: [Success] with the created event (including its server id), or a
  ///   typed failure (ValidationFailure if the command is invalid).
  /// - Side effects: writes to the user's Google Calendar.
  Future<Result<CalendarEvent>> createEvent(CreateEventCommand command);

  /// Update an existing event on the primary calendar.
  ///
  /// - Input: a validated [UpdateEventCommand] (must carry the event id).
  /// - Output: [Success] with the updated event, or a typed failure.
  /// - Side effects: overwrites the event's fields in Google Calendar.
  Future<Result<CalendarEvent>> updateEvent(UpdateEventCommand command);

  /// Delete an event from the primary calendar by its id.
  ///
  /// - Side effects: permanently removes the event from Google Calendar.
  Future<Result<void>> deleteEvent(String eventId);
}

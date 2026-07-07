/// Purpose: Raw I/O against the Google Calendar API ("gateway").
/// Responsibilities: Call the Calendar REST API (list/insert/update/delete) and
/// map DTOs ↔ [CalendarEvent]. No UI, no business rules.
/// Dependencies: googleapis Calendar, GoogleApiClient.
library;

import 'package:googleapis/calendar/v3.dart' as gcal;

import '../../../../core/datetime/device_timezone.dart';
import '../../../../core/google/google_api_client.dart';
import '../../../../core/google/google_scopes.dart';
import '../../../../core/result/failure.dart';
import '../../../../core/result/result.dart';
import '../domain/commands/calendar_commands.dart';
import '../domain/entities/calendar_event.dart';

class GoogleCalendarGateway {
  GoogleCalendarGateway(this._apiClient, this._timezone);

  final GoogleApiClient _apiClient;
  final DeviceTimezone _timezone;

  static const String _primaryCalendar = 'primary';

  /// Lists the next [maxResults] upcoming events on the primary calendar.
  Future<Result<List<CalendarEvent>>> listUpcoming(int maxResults) {
    return _withApi((api) async {
      final response = await api.events.list(
        _primaryCalendar,
        timeMin: DateTime.now().toUtc(),
        singleEvents: true,
        orderBy: 'startTime',
        maxResults: maxResults,
      );
      return _mapEvents(response);
    });
  }

  /// Lists events whose start falls within [start]..[end].
  Future<Result<List<CalendarEvent>>> listRange(DateTime start, DateTime end) {
    return _withApi((api) async {
      final response = await api.events.list(
        _primaryCalendar,
        timeMin: start.toUtc(),
        timeMax: end.toUtc(),
        singleEvents: true,
        orderBy: 'startTime',
        maxResults: 2500,
      );
      return _mapEvents(response);
    });
  }

  /// Inserts a new event and returns the created [CalendarEvent].
  Future<Result<CalendarEvent>> insert(CreateEventCommand command) {
    return _withApi((api) async {
      final dto = _buildDto(
        timeZone: await _timezone.name(),
        title: command.title,
        start: command.start,
        end: command.end,
        allDay: command.allDay,
        location: command.location,
        description: command.description,
        attendees: command.attendees,
        reminderMinutes: command.reminderMinutes,
        recurrenceRule: command.recurrenceRule,
      );
      // sendUpdates: 'all' tells Google to email invitations to any attendees;
      // without it the event is created silently and guests are never notified.
      final created = await api.events.insert(
        dto,
        _primaryCalendar,
        sendUpdates: 'all',
      );
      return _requireEntity(created);
    });
  }

  /// Updates an existing event and returns the updated [CalendarEvent].
  Future<Result<CalendarEvent>> update(UpdateEventCommand command) {
    return _withApi((api) async {
      final dto = _buildDto(
        timeZone: await _timezone.name(),
        title: command.title,
        start: command.start,
        end: command.end,
        allDay: command.allDay,
        location: command.location,
        description: command.description,
        attendees: command.attendees,
        reminderMinutes: command.reminderMinutes,
        recurrenceRule: command.recurrenceRule,
      );
      // Notify attendees of the change (new time, location, guest list, etc.).
      final updated = await api.events.update(
        dto,
        _primaryCalendar,
        command.eventId,
        sendUpdates: 'all',
      );
      return _requireEntity(updated);
    });
  }

  /// Deletes the event with [eventId].
  Future<Result<void>> delete(String eventId) {
    return _withApi((api) async {
      // Notify attendees the event was cancelled.
      await api.events.delete(_primaryCalendar, eventId, sendUpdates: 'all');
      return const Success(null);
    });
  }

  // --- helpers ---------------------------------------------------------------

  /// Obtains an authenticated Calendar API and runs [action], translating
  /// transport errors to a [NetworkFailure].
  Future<Result<T>> _withApi<T>(
    Future<Result<T>> Function(gcal.CalendarApi api) action,
  ) async {
    final clientResult =
        await _apiClient.authenticatedClient(const [GoogleScopes.calendar]);
    switch (clientResult) {
      case Err(:final failure):
        return Err(failure);
      case Success(:final value):
        try {
          return await action(gcal.CalendarApi(value));
        } catch (e) {
          return Err(NetworkFailure('Calendar API error: $e'));
        }
    }
  }

  Result<List<CalendarEvent>> _mapEvents(gcal.Events response) {
    final events = (response.items ?? const <gcal.Event>[])
        .map(_toEntity)
        .whereType<CalendarEvent>()
        .toList();
    return Success(events);
  }

  Result<CalendarEvent> _requireEntity(gcal.Event event) {
    final entity = _toEntity(event);
    if (entity == null) {
      return const Err(UnknownFailure('Event was missing required fields.'));
    }
    return Success(entity);
  }

  gcal.Event _buildDto({
    required String timeZone,
    required String title,
    required DateTime start,
    required DateTime end,
    required bool allDay,
    String? location,
    String? description,
    List<String> attendees = const [],
    int? reminderMinutes,
    String? recurrenceRule,
  }) {
    final event = gcal.Event(
      summary: title,
      location: location,
      description: description,
    );

    if (allDay) {
      event.start =
          gcal.EventDateTime(date: DateTime(start.year, start.month, start.day));
      event.end = gcal.EventDateTime(date: DateTime(end.year, end.month, end.day));
    } else {
      // Send the absolute instant (UTC) tagged with the device's real IANA zone
      // so Google displays it in the user's local timezone, not UTC.
      event.start = gcal.EventDateTime(dateTime: start.toUtc(), timeZone: timeZone);
      event.end = gcal.EventDateTime(dateTime: end.toUtc(), timeZone: timeZone);
    }

    if (attendees.isNotEmpty) {
      event.attendees = [
        for (final email in attendees) gcal.EventAttendee(email: email),
      ];
    }

    if (reminderMinutes != null) {
      event.reminders = gcal.EventReminders(
        useDefault: false,
        overrides: [gcal.EventReminder(method: 'popup', minutes: reminderMinutes)],
      );
    }

    if (recurrenceRule != null && recurrenceRule.isNotEmpty) {
      event.recurrence = [recurrenceRule];
    }

    return event;
  }

  /// Maps a googleapis [gcal.Event] to a domain [CalendarEvent]; returns null
  /// for events without a usable start time.
  CalendarEvent? _toEntity(gcal.Event event) {
    final id = event.id;
    if (id == null) return null;

    final isAllDay = event.start?.date != null;
    final start = event.start?.dateTime ?? event.start?.date;
    final end = event.end?.dateTime ?? event.end?.date ?? start;
    if (start == null) return null;

    final overrides = event.reminders?.overrides;
    final reminderMinutes =
        (overrides != null && overrides.isNotEmpty) ? overrides.first.minutes : null;

    final recurrence = event.recurrence;
    final recurrenceRule =
        (recurrence != null && recurrence.isNotEmpty) ? recurrence.first : null;

    return CalendarEvent(
      id: id,
      title: event.summary ?? '(no title)',
      start: start.toLocal(),
      end: (end ?? start).toLocal(),
      allDay: isAllDay,
      location: event.location,
      description: event.description,
      attendees: [
        for (final a in event.attendees ?? const <gcal.EventAttendee>[])
          if (a.email != null) a.email!,
      ],
      reminderMinutes: reminderMinutes,
      recurrenceRule: recurrenceRule,
    );
  }
}

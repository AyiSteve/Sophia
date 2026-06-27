/// Purpose: Riverpod providers for the calendar feature.
/// Responsibilities: Wire the gateway + service; expose month/selected-day
/// state, events grouped by day for the visible month, and add/delete actions.
/// Dependencies: flutter_riverpod, google_providers, calendar data/domain.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/google_providers.dart';
import '../../../core/result/result.dart';
import '../../../core/telemetry/telemetry_service.dart';
import '../data/calendar_service_impl.dart';
import '../data/google_calendar_gateway.dart';
import '../domain/commands/calendar_commands.dart';
import '../domain/entities/calendar_event.dart';
import '../domain/services/calendar_service.dart';

final _calendarGatewayProvider = Provider<GoogleCalendarGateway>(
  (ref) => GoogleCalendarGateway(
    ref.watch(googleApiClientProvider),
    ref.watch(deviceTimezoneProvider),
  ),
);

/// The calendar façade implementation.
final calendarServiceProvider = Provider<CalendarService>(
  (ref) => CalendarServiceImpl(ref.watch(_calendarGatewayProvider)),
);

/// Normalises a date to midnight UTC so it can key the events-by-day map and be
/// compared with table_calendar's day cells.
DateTime dayKey(DateTime d) => DateTime.utc(d.year, d.month, d.day);

/// The month currently shown by the calendar (any day within it).
final focusedDayProvider = StateProvider<DateTime>((ref) => DateTime.now());

/// The day the user has tapped; its events are listed below the calendar.
final selectedDayProvider = StateProvider<DateTime>((ref) => DateTime.now());

/// Events for the focused month (padded a week each side so trailing/leading
/// grid cells also show dots), grouped by [dayKey]. Throws the [Failure] on
/// error so it surfaces as `AsyncError`.
final monthEventsProvider =
    FutureProvider.autoDispose<Map<DateTime, List<CalendarEvent>>>((ref) async {
  final focused = ref.watch(focusedDayProvider);
  final firstOfMonth = DateTime(focused.year, focused.month, 1);
  final start = firstOfMonth.subtract(const Duration(days: 7));
  final end = DateTime(focused.year, focused.month + 1, 1)
      .add(const Duration(days: 7));

  final result =
      await ref.watch(calendarServiceProvider).eventsInRange(start, end);
  return result.fold(
    (events) {
      final grouped = <DateTime, List<CalendarEvent>>{};
      for (final event in events) {
        (grouped[dayKey(event.start)] ??= []).add(event);
      }
      return grouped;
    },
    (failure) => throw failure,
  );
});

/// Add/delete actions that refresh the month view on success.
final calendarActionsProvider =
    Provider<CalendarActions>((ref) => CalendarActions(ref));

class CalendarActions {
  CalendarActions(this._ref);

  final Ref _ref;

  Future<Result<CalendarEvent>> add(CreateEventCommand command) async {
    final result = await _ref.read(telemetryServiceProvider).track(
        'calendar.create',
        () => _ref.read(calendarServiceProvider).createEvent(command));
    if (result.isSuccess) _ref.invalidate(monthEventsProvider);
    return result;
  }

  Future<Result<CalendarEvent>> update(UpdateEventCommand command) async {
    final result = await _ref.read(telemetryServiceProvider).track(
        'calendar.update',
        () => _ref.read(calendarServiceProvider).updateEvent(command));
    if (result.isSuccess) _ref.invalidate(monthEventsProvider);
    return result;
  }

  Future<Result<void>> delete(String eventId) async {
    final result = await _ref.read(telemetryServiceProvider).track(
        'calendar.delete',
        () => _ref.read(calendarServiceProvider).deleteEvent(eventId));
    if (result.isSuccess) _ref.invalidate(monthEventsProvider);
    return result;
  }
}

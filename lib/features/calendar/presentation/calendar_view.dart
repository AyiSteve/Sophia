/// Purpose: Interactive month calendar — pick a day, see its events, add new
/// events (＋), and delete existing ones. Writes through to Google Calendar.
/// Responsibilities: Render TableCalendar + the selected day's event list.
/// State and I/O live in calendar_providers; this file is presentation only.
/// Dependencies: flutter, flutter_riverpod, table_calendar, calendar providers.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:table_calendar/table_calendar.dart';

import '../../../core/result/failure.dart';
import '../domain/entities/calendar_event.dart';
import 'calendar_providers.dart';
import 'event_editor_screen.dart';
import 'widgets/event_tile.dart';

class CalendarView extends ConsumerWidget {
  const CalendarView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final focusedDay = ref.watch(focusedDayProvider);
    final selectedDay = ref.watch(selectedDayProvider);
    final eventsAsync = ref.watch(monthEventsProvider);

    final eventsByDay = eventsAsync.valueOrNull ?? const {};
    List<CalendarEvent> eventsFor(DateTime day) =>
        eventsByDay[dayKey(day)] ?? const [];

    final selectedEvents = eventsFor(selectedDay);

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_calendar',
        onPressed: () => openEventEditor(context, initialDay: selectedDay),
        icon: const Icon(Icons.add),
        label: const Text('Add'),
      ),
      body: Column(
        children: [
          TableCalendar<CalendarEvent>(
            firstDay: DateTime.utc(2000, 1, 1),
            lastDay: DateTime.utc(2100, 12, 31),
            focusedDay: focusedDay,
            selectedDayPredicate: (day) => isSameDay(day, selectedDay),
            eventLoader: eventsFor,
            calendarFormat: CalendarFormat.month,
            availableGestures: AvailableGestures.horizontalSwipe,
            startingDayOfWeek: StartingDayOfWeek.monday,
            headerStyle: const HeaderStyle(
              formatButtonVisible: false,
              titleCentered: true,
            ),
            calendarStyle: CalendarStyle(
              markerDecoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary,
                shape: BoxShape.circle,
              ),
            ),
            onDaySelected: (selected, focused) {
              ref.read(selectedDayProvider.notifier).state = selected;
              ref.read(focusedDayProvider.notifier).state = focused;
            },
            onPageChanged: (focused) {
              ref.read(focusedDayProvider.notifier).state = focused;
            },
          ),
          const Divider(height: 1),
          if (eventsAsync.isLoading)
            const LinearProgressIndicator(minHeight: 2),
          if (eventsAsync.hasError)
            _InlineError(error: eventsAsync.error!),
          Expanded(
            child: _DayEventList(
              day: selectedDay,
              events: selectedEvents,
            ),
          ),
        ],
      ),
    );
  }
}

class _DayEventList extends ConsumerWidget {
  const _DayEventList({required this.day, required this.events});

  final DateTime day;
  final List<CalendarEvent> events;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (events.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('No events this day. Tap “Add” to create one.'),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 88),
      itemCount: events.length,
      itemBuilder: (context, index) {
        final event = events[index];
        return Dismissible(
          key: ValueKey(event.id),
          direction: DismissDirection.endToStart,
          background: Container(
            color: Theme.of(context).colorScheme.errorContainer,
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 20),
            child: const Icon(Icons.delete_outline),
          ),
          confirmDismiss: (_) => _confirmDelete(context, event),
          onDismissed: (_) => _delete(context, ref, event),
          child: EventTile(
            event: event,
            onTap: () =>
                openEventEditor(context, existing: event, initialDay: day),
          ),
        );
      },
    );
  }

  Future<bool> _confirmDelete(BuildContext context, CalendarEvent event) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete event?'),
        content: Text('“${event.title}” will be removed from Google Calendar.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  Future<void> _delete(
      BuildContext context, WidgetRef ref, CalendarEvent event) async {
    final result = await ref.read(calendarActionsProvider).delete(event.id);
    if (!context.mounted) return;
    result.fold(
      (_) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Deleted “${event.title}”.')),
      ),
      (failure) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(failure.message)),
      ),
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    final message =
        error is Failure ? (error as Failure).message : error.toString();
    return Container(
      width: double.infinity,
      color: Theme.of(context).colorScheme.errorContainer,
      padding: const EdgeInsets.all(8),
      child: Text(message, textAlign: TextAlign.center),
    );
  }
}

/// Purpose: Schedules local notifications ahead of time so Sophie reminds the
/// user as things approach — calendar events (auto, every scan) and one-off
/// reminders Sophie or the user creates (e.g. an email deadline). iOS delivers
/// these at their time even when the app is closed, so no push server is needed.
/// Responsibilities: sync calendar → scheduled reminders (idempotent, prunes
/// deleted events); create/list/cancel AI reminders; persist via ReminderStore.
/// Dependencies: flutter_riverpod, NotificationService, calendar + tz providers.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/notifications/notification_providers.dart';
import '../../../core/providers/google_providers.dart';
import '../../calendar/presentation/calendar_providers.dart';
import '../../privacy/presentation/ai_access_providers.dart';
import 'reminder_store.dart';

final reminderStoreProvider = Provider<ReminderStore>(
  (ref) => ReminderStore(ref.watch(firebaseAuthProvider)),
);

final reminderSchedulerProvider =
    Provider<ReminderScheduler>((ref) => ReminderScheduler(ref));

class ReminderScheduler {
  ReminderScheduler(this._ref);

  final Ref _ref;

  /// Minutes before an event to fire its reminder.
  static const int leadMinutes = 15;

  /// Imminent events already alerted this session (fire-once guard so a re-scan
  /// doesn't re-notify for an event whose lead window has already passed).
  final Set<int> _firedImminent = {};

  int _calIdFor(String eventId) => 'cal_$eventId'.hashCode & 0x7fffffff;

  /// Reschedules local reminders for upcoming calendar events (next 7 days).
  /// Safe to call repeatedly — same event → same id, so it replaces (not dupes),
  /// and reminders for deleted events are cancelled.
  Future<void> syncCalendar() async {
    final access = await _ref.read(aiAccessStoreProvider).load();
    if (!access.calendar) return;
    final tzName = await _ref.read(deviceTimezoneProvider).name();
    final notif = _ref.read(notificationServiceProvider);
    final now = DateTime.now();
    final result = await _ref
        .read(calendarServiceProvider)
        .eventsInRange(now, now.add(const Duration(days: 7)));
    final events = result.valueOrNull;
    if (events == null) return;

    final store = _ref.read(reminderStoreProvider);
    final previous = await store.calendarIds();
    final current = <int>{};

    for (final e in events) {
      if (e.allDay || !e.start.isAfter(now)) continue;
      final id = _calIdFor(e.id);
      current.add(id);
      final loc = (e.location != null && e.location!.isNotEmpty)
          ? ' · ${e.location}'
          : '';
      final leadTime = e.start.subtract(const Duration(minutes: leadMinutes));
      if (leadTime.isAfter(now)) {
        // Far enough out: schedule the reminder for 15 min before it starts.
        await notif.scheduleAt(
          id: id,
          title: '📅 ${e.title}',
          body: 'Starts in $leadMinutes min$loc',
          when: leadTime,
          timezoneName: tzName,
        );
      } else if (!_firedImminent.contains(id)) {
        // Already inside the lead window when we scanned: alert almost now, once.
        _firedImminent.add(id);
        final mins = e.start.difference(now).inMinutes;
        await notif.scheduleAt(
          id: id,
          title: '📅 ${e.title}',
          body: 'Starts in ${mins <= 0 ? 'less than a' : mins} min$loc',
          when: now.add(const Duration(seconds: 2)),
          timezoneName: tzName,
        );
      }
    }

    for (final id in previous.difference(current)) {
      await notif.cancel(id);
    }
    await store.setCalendarIds(current);
  }

  /// Creates a one-off reminder that fires at [when] (used by set_reminder).
  Future<int> create({
    required String title,
    required String body,
    required DateTime when,
  }) async {
    final tzName = await _ref.read(deviceTimezoneProvider).name();
    final store = _ref.read(reminderStoreProvider);
    final list = _prune(await store.aiReminders());
    final id = _uniqueId(list);
    await _ref.read(notificationServiceProvider).scheduleAt(
          id: id,
          title: title,
          body: body,
          when: when,
          timezoneName: tzName,
        );
    list.add(ReminderRecord(
        id: id, title: title, body: body, whenIso: when.toIso8601String()));
    await store.setAiReminders(list);
    return id;
  }

  Future<List<ReminderRecord>> list() async {
    final store = _ref.read(reminderStoreProvider);
    final pruned = _prune(await store.aiReminders());
    await store.setAiReminders(pruned);
    return pruned;
  }

  Future<bool> cancel(int id) async {
    final store = _ref.read(reminderStoreProvider);
    final list = await store.aiReminders();
    final before = list.length;
    list.removeWhere((r) => r.id == id);
    await _ref.read(notificationServiceProvider).cancel(id);
    await store.setAiReminders(list);
    return list.length < before;
  }

  /// Drops reminders that already fired (older than an hour ago).
  List<ReminderRecord> _prune(List<ReminderRecord> list) {
    final cutoff = DateTime.now().subtract(const Duration(hours: 1));
    return [
      for (final r in list)
        if ((DateTime.tryParse(r.whenIso) ?? DateTime.now()).isAfter(cutoff)) r,
    ];
  }

  int _uniqueId(List<ReminderRecord> list) {
    final used = {for (final r in list) r.id};
    var id = DateTime.now().microsecondsSinceEpoch & 0x7fffffff;
    while (used.contains(id)) {
      id = (id + 1) & 0x7fffffff;
    }
    return id;
  }
}

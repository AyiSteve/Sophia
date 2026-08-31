/// Purpose: Thin wrapper over flutter_local_notifications for showing local
/// alerts (e.g. an important new email). Requests permission on first init and
/// exposes status for the developer screen.
/// Responsibilities: init + show; report permission/pending/last-sent.
/// Dependencies: flutter_local_notifications.
library;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  bool _tzReady = false;
  int _id = 0;

  /// When the last notification was shown (for the developer screen).
  DateTime? lastSentAt;

  Future<void> init() async {
    if (_initialized) return;
    const settings = InitializationSettings(
      iOS: DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      ),
    );
    await _plugin.initialize(settings);
    _initialized = true;
  }

  /// Explicitly (re)requests iOS notification permission. Returns true if the
  /// user has granted it. Safe to call after [init]; the OS only shows the
  /// prompt once — subsequent calls just report the current state.
  Future<bool> requestPermission() async {
    await init();
    try {
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      final granted = await ios?.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      return granted ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Shows a local notification (also presented while the app is foregrounded).
  Future<void> show(String title, String body) async {
    await init();
    const details = NotificationDetails(
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBanner: true,
        presentSound: true,
      ),
    );
    _id = (_id + 1) & 0x7fffffff;
    await _plugin.show(_id, title, body, details);
    lastSentAt = DateTime.now();
  }

  /// Initializes the timezone database + local zone (needed by [scheduleAt]).
  /// [ianaName] is the device zone id (e.g. "America/Vancouver").
  Future<void> _ensureTimezone(String ianaName) async {
    if (_tzReady) return;
    tzdata.initializeTimeZones();
    try {
      tz.setLocalLocation(tz.getLocation(ianaName));
    } catch (_) {
      // Unknown id → leave tz.local at its default (UTC); times still fire.
    }
    _tzReady = true;
  }

  /// Schedules a notification for a FUTURE [when]. iOS delivers it at that time
  /// even if the app is closed — this is how Sophie reminds you as something
  /// approaches without any push server. No-op if [when] is in the past.
  /// [id] is stable so re-scheduling the same reminder replaces (not dupes) it.
  Future<void> scheduleAt({
    required int id,
    required String title,
    required String body,
    required DateTime when,
    required String timezoneName,
  }) async {
    await init();
    await _ensureTimezone(timezoneName);
    final scheduled = tz.TZDateTime.from(when, tz.local);
    if (scheduled.isBefore(tz.TZDateTime.now(tz.local))) return;
    const details = NotificationDetails(
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBanner: true,
        presentSound: true,
      ),
    );
    await _plugin.zonedSchedule(
      id,
      title,
      body,
      scheduled,
      details,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
    );
  }

  /// Cancels a scheduled/shown notification by id.
  Future<void> cancel(int id) => _plugin.cancel(id);

  /// The ids of all pending (scheduled, not yet delivered) notifications.
  Future<List<int>> pendingIds() async {
    try {
      final pending = await _plugin.pendingNotificationRequests();
      return [for (final r in pending) r.id];
    } catch (_) {
      return const [];
    }
  }

  /// iOS permission state: true=granted, false=denied, null=unknown.
  Future<bool?> isEnabled() async {
    try {
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      final opts = await ios?.checkPermissions();
      return opts?.isEnabled;
    } catch (_) {
      return null;
    }
  }

  /// Number of pending (scheduled, not yet delivered) notifications.
  Future<int> pendingCount() async {
    try {
      final pending = await _plugin.pendingNotificationRequests();
      return pending.length;
    } catch (_) {
      return 0;
    }
  }
}

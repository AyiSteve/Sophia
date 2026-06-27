/// Purpose: Thin wrapper over flutter_local_notifications for showing local
/// alerts (e.g. an important new email). Requests permission on first init and
/// exposes status for the developer screen.
/// Responsibilities: init + show; report permission/pending/last-sent.
/// Dependencies: flutter_local_notifications.
library;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class NotificationService {
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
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

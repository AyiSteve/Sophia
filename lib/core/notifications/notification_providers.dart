/// Purpose: Shared provider for the single NotificationService instance (so the
/// email monitor, health checks, and developer screen see the same state).
/// Dependencies: flutter_riverpod, NotificationService.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'notification_service.dart';

final notificationServiceProvider =
    Provider<NotificationService>((ref) => NotificationService());

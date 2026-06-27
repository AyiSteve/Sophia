/// Purpose: On-demand health probes for the developer screen. Exercises the live
/// services (small reads) and reports pass/fail. Routes through the same Result
/// layer, so each probe is also recorded by telemetry.
/// Responsibilities: Test Firebase, Calendar, Docs+Drive, Gmail, Notifications.
/// Dependencies: flutter_riverpod, feature service providers, telemetry.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/calendar/presentation/calendar_providers.dart';
import '../../features/documents/presentation/document_providers.dart';
import '../../features/gmail/presentation/gmail_providers.dart';
import '../notifications/notification_providers.dart';
import '../providers/google_providers.dart';
import '../result/result.dart';
import '../telemetry/telemetry_service.dart';
import 'health_result.dart';

final healthCheckServiceProvider =
    Provider<HealthCheckService>((ref) => HealthCheckService(ref));

class HealthCheckService {
  HealthCheckService(this._ref);

  final Ref _ref;

  /// Runs every probe and returns the results in display order.
  Future<List<HealthResult>> runAll() async {
    return [
      await _firebase(),
      await _calendar(),
      await _docsDrive(),
      await _gmail(),
      await _notifications(),
    ];
  }

  Future<HealthResult> _firebase() async {
    final sw = Stopwatch()..start();
    final user = _ref.read(firebaseAuthProvider).currentUser;
    if (user == null) {
      return const HealthResult(
          name: 'Firebase Auth', status: HealthStatus.skipped, detail: 'Signed out');
    }
    try {
      // Forces a token refresh — a real round-trip to Firebase Auth.
      await user.getIdToken(true);
      sw.stop();
      return HealthResult(
          name: 'Firebase Auth',
          status: HealthStatus.ok,
          durationMs: sw.elapsedMilliseconds);
    } catch (e) {
      return HealthResult(
          name: 'Firebase Auth', status: HealthStatus.fail, detail: '$e');
    }
  }

  Future<HealthResult> _calendar() async {
    final now = DateTime.now();
    final result = await _ref.read(telemetryServiceProvider).track(
          'health.calendar',
          () => _ref
              .read(calendarServiceProvider)
              .eventsInRange(now, now.add(const Duration(days: 1))),
        );
    return _fromResult('Google Calendar', result);
  }

  Future<HealthResult> _docsDrive() async {
    final result = await _ref.read(telemetryServiceProvider).track(
          'health.docs',
          () => _ref.read(documentServiceProvider).listDocuments(),
        );
    return _fromResult('Google Docs & Drive', result);
  }

  Future<HealthResult> _gmail() async {
    final result = await _ref.read(telemetryServiceProvider).track(
          'health.gmail',
          () => _ref.read(gmailServiceProvider).listInbox(maxResults: 1),
        );
    return _fromResult('Gmail', result);
  }

  Future<HealthResult> _notifications() async {
    final granted = await _ref.read(notificationServiceProvider).isEnabled();
    return HealthResult(
      name: 'Notifications',
      status: granted == true
          ? HealthStatus.ok
          : (granted == false ? HealthStatus.fail : HealthStatus.skipped),
      detail: granted == null
          ? 'Unknown'
          : (granted ? 'Permission granted' : 'Permission denied'),
    );
  }

  HealthResult _fromResult<T>(String name, Result<T> result) {
    return result.fold(
      (_) => HealthResult(name: name, status: HealthStatus.ok),
      (failure) =>
          HealthResult(name: name, status: HealthStatus.fail, detail: failure.message),
    );
  }
}

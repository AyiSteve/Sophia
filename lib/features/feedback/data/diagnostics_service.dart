/// Purpose: Builds a REDACTED diagnostics report for beta bug reports.
/// Responsibilities: Gather app version/platform/env, auth/connection status,
/// and recent operation history (metadata only).
/// SECURITY: contains NO sensitive content — no email bodies, document text,
/// calendar descriptions, OAuth tokens, or AI conversations. Only operation
/// names, statuses, error codes, timings, and an anonymized user hash.
/// Dependencies: flutter_riverpod, developer info + telemetry services.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/datetime/date_formatting.dart';
import '../../../core/telemetry/telemetry_service.dart';
import '../../developer/services/developer_info_service.dart';

final diagnosticsServiceProvider =
    Provider<DiagnosticsService>((ref) => DiagnosticsService(ref));

class DiagnosticsService {
  DiagnosticsService(this._ref);

  final Ref _ref;

  Future<String> build() async {
    final dev = _ref.read(developerInfoServiceProvider);
    final telemetry = _ref.read(telemetryServiceProvider);
    final app = await dev.appInfo();
    final auth = await dev.authInfo();
    final events = telemetry.recent.take(50).toList();

    final b = StringBuffer();
    b.writeln('Sophie diagnostics (no private content)');
    b.writeln('App: ${app.version} (${app.build}) · ${app.platform} · ${app.environment}');
    b.writeln('Firebase signed in: ${auth.firebaseSignedIn}');
    b.writeln('Google connected: ${auth.googleConnected} · '
        'scopes ${auth.grantedScopeCount}/${auth.requestedScopeCount}');
    b.writeln('User: ${events.isNotEmpty ? events.first.userHash : 'anon'}');
    b.writeln('Last successful op: ${telemetry.lastSuccessAt ?? '—'}');
    b.writeln('');
    b.writeln('Recent operations (metadata only):');
    if (events.isEmpty) {
      b.writeln('  (none)');
    } else {
      for (final e in events) {
        final outcome =
            e.success ? 'ok ${e.durationMs}ms' : 'FAIL ${e.errorCode}';
        b.writeln('  ${e.timestamp.hms} ${e.operation} $outcome');
      }
    }
    return b.toString();
  }
}

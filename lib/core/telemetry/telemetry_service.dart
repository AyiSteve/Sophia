/// Purpose: The single hook for operation telemetry. Wrap any service call that
/// returns a [Result] with [track]; it records the outcome (metadata only).
/// This is the layer the future Admin Dashboard reads — add a sink in [_record]
/// to forward events to Firestore/backend without touching any feature code.
/// Responsibilities: time calls, record success/failure off the Result, keep a
/// bounded in-memory buffer for the developer screen, anonymize the user id.
/// SECURITY: never records user content (bodies, doc text, descriptions, tokens,
/// AI prompts/responses) — only operation name, status, error code, timing.
/// Dependencies: flutter_riverpod, firebase_auth, core Result + logging.
library;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logging/app_logger.dart';
import '../logging/crash_reporter.dart';
import '../providers/google_providers.dart';
import '../result/failure.dart';
import '../result/result.dart';
import 'telemetry_event.dart';

final telemetryServiceProvider = Provider<TelemetryService>(
  (ref) => TelemetryService(ref.watch(firebaseAuthProvider)),
);

class TelemetryService {
  TelemetryService(this._auth);

  final FirebaseAuth _auth;
  final List<TelemetryEvent> _events = [];
  String? _lastUserHashSet;
  static const int _cap = 200;

  /// Most-recent-first view of recorded events (for the developer screen).
  List<TelemetryEvent> get recent => List.unmodifiable(_events.reversed);

  /// Timestamp of the last successful operation (a cheap "last sync" signal).
  DateTime? get lastSuccessAt {
    for (final e in _events.reversed) {
      if (e.success) return e.timestamp;
    }
    return null;
  }

  /// Wrap a Result-returning call: times it, records the outcome, returns it
  /// unchanged. This is the ONLY logging hook features need.
  Future<Result<T>> track<T>(
      String operation, Future<Result<T>> Function() run) async {
    final sw = Stopwatch()..start();
    final result = await run();
    sw.stop();
    _record(operation, result.isSuccess, result.failureOrNull, sw.elapsedMilliseconds);
    return result;
  }

  /// Record a known failure outside the Result path (e.g. a thrown error).
  void recordFailure(String operation, Failure failure, {int durationMs = 0}) {
    _record(operation, false, failure, durationMs);
  }

  /// Record a one-off successful event (e.g. a test notification, feedback sent).
  void recordOk(String operation) => _record(operation, true, null, 0);

  void _record(String operation, bool success, Failure? failure, int durationMs) {
    final hash = _userHash();
    final event = TelemetryEvent(
      operation: operation,
      success: success,
      errorCode: failure == null ? null : _errorCode(failure),
      timestamp: DateTime.now(),
      durationMs: durationMs,
      userHash: hash,
    );
    _events.add(event);
    if (_events.length > _cap) _events.removeAt(0);

    final summary =
        '$operation ${success ? 'ok' : 'FAIL ${event.errorCode}'} ${durationMs}ms';
    AppLogger.info('telemetry $summary');

    // Centralized crash/error reporting: breadcrumb every op; non-fatal on fail.
    if (_lastUserHashSet != hash) {
      _lastUserHashSet = hash;
      CrashReporter.setUserHash(hash);
    }
    CrashReporter.log(summary);
    if (!success) {
      CrashReporter.recordNonFatal(operation, code: event.errorCode);
    }

    // FUTURE (Admin Dashboard): forward `event` to Firestore/backend here.
    // _sink?.add(event);
  }

  /// Failure type + optional code — never the message (could carry content).
  String _errorCode(Failure failure) =>
      failure.code == null ? '${failure.runtimeType}' : '${failure.runtimeType}:${failure.code}';

  /// Non-reversible FNV-1a hash of the uid, so events can be grouped without
  /// storing the raw id. Returns 'anon' when signed out.
  String _userHash() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return 'anon';
    var hash = 0x811c9dc5;
    for (final unit in uid.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }
}

/// Purpose: One recorded operation outcome. Metadata only — NEVER user content.
/// Responsibilities: Hold operation/status/error-code/timestamp/duration/uidHash.
/// Dependencies: none (pure Dart).
library;

class TelemetryEvent {
  const TelemetryEvent({
    required this.operation,
    required this.success,
    required this.timestamp,
    required this.durationMs,
    required this.userHash,
    this.errorCode,
  });

  /// Dotted operation name, e.g. 'calendar.create', 'auth.signIn'.
  final String operation;
  final bool success;

  /// Failure type (+ optional code), e.g. 'NetworkFailure:503'. Null on success.
  final String? errorCode;

  final DateTime timestamp;
  final int durationMs;

  /// Anonymized user id (non-reversible hash), or 'anon'.
  final String userHash;
}

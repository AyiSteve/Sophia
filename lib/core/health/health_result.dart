/// Purpose: Result of a single connectivity/health probe.
/// Responsibilities: Hold name/status/detail/timing.
/// Dependencies: none (pure Dart).
library;

enum HealthStatus { ok, fail, skipped }

class HealthResult {
  const HealthResult({
    required this.name,
    required this.status,
    this.detail,
    this.durationMs,
  });

  final String name;
  final HealthStatus status;
  final String? detail;
  final int? durationMs;
}

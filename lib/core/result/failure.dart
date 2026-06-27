/// Purpose: Typed failure hierarchy returned by services instead of thrown
/// exceptions, so every outcome is structured and recoverable.
/// Responsibilities: Enumerate the categories of failure the app can produce.
/// Dependencies: none (pure Dart).
library;

/// Base type for all recoverable failures crossing a service boundary.
sealed class Failure {
  const Failure(this.message, {this.code});

  /// Human-readable description (safe to surface in UI/logs).
  final String message;

  /// Optional machine code (e.g. a Firebase/Google error code).
  final String? code;

  @override
  String toString() => '$runtimeType(${code ?? '-'}): $message';
}

/// Network/connectivity or remote-API transport failure.
final class NetworkFailure extends Failure {
  const NetworkFailure(super.message, {super.code});
}

/// Authentication/identity failure (sign-in, token, credential).
final class AuthFailure extends Failure {
  const AuthFailure(super.message, {super.code});
}

/// Caller is authenticated but lacks the required scope/permission.
final class PermissionFailure extends Failure {
  const PermissionFailure(super.message, {super.code});
}

/// Requested resource does not exist.
final class NotFoundFailure extends Failure {
  const NotFoundFailure(super.message, {super.code});
}

/// Input failed validation before any I/O was attempted.
final class ValidationFailure extends Failure {
  const ValidationFailure(super.message, {super.code});
}

/// User deliberately aborted the operation (e.g. dismissed Google Sign-In).
final class CancelledFailure extends Failure {
  const CancelledFailure(super.message, {super.code});
}

/// Anything not otherwise classified.
final class UnknownFailure extends Failure {
  const UnknownFailure(super.message, {super.code});
}

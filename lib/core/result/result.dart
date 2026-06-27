/// Purpose: A success-or-failure return type so services never throw across
/// their public boundary. This is the structured-outcome contract the UI (and a
/// future AI layer) consumes.
/// Responsibilities: Wrap either a value or a [Failure]; provide ergonomic
/// access helpers and folding.
/// Dependencies: core/result/failure.dart.
library;

import 'failure.dart';

/// Result of an operation: either [Success] with a value or [Err] with a [Failure].
sealed class Result<T> {
  const Result();

  /// True when this is a [Success].
  bool get isSuccess => this is Success<T>;

  /// The value if successful, otherwise null.
  T? get valueOrNull => switch (this) {
        Success<T>(:final value) => value,
        Err<T>() => null,
      };

  /// The failure if unsuccessful, otherwise null.
  Failure? get failureOrNull => switch (this) {
        Success<T>() => null,
        Err<T>(:final failure) => failure,
      };

  /// Collapse both branches into a single value.
  R fold<R>(R Function(T value) onSuccess, R Function(Failure failure) onFailure) =>
      switch (this) {
        Success<T>(:final value) => onSuccess(value),
        Err<T>(:final failure) => onFailure(failure),
      };
}

/// Successful outcome carrying a [value].
final class Success<T> extends Result<T> {
  const Success(this.value);
  final T value;
}

/// Failed outcome carrying a [failure].
final class Err<T> extends Result<T> {
  const Err(this.failure);
  final Failure failure;
}

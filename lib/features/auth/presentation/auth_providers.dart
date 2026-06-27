/// Purpose: Riverpod providers + controller for authentication.
/// Responsibilities: Expose the AuthService, the reactive auth state, and a
/// controller that drives sign-in/out with loading/error state for the UI.
/// Dependencies: flutter_riverpod, google_providers, auth data/domain.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/metrics/usage_metrics_service.dart';
import '../../../core/providers/google_providers.dart';
import '../../../core/telemetry/telemetry_service.dart';
import '../data/auth_service_impl.dart';
import '../domain/entities/sophie_user.dart';
import '../domain/services/auth_service.dart';

/// The authentication façade implementation.
final authServiceProvider = Provider<AuthService>(
  (ref) => AuthServiceImpl(
    firebaseAuth: ref.watch(firebaseAuthProvider),
    googleSignIn: ref.watch(googleSignInProvider),
  ),
);

/// Reactive stream of the signed-in user (null when signed out).
final authStateProvider = StreamProvider<SophieUser?>(
  (ref) => ref.watch(authServiceProvider).authStateChanges(),
);

/// Drives sign-in/out actions and surfaces loading/error state to the UI.
/// Kept alive (not auto-dispose): sign-out unmounts its watchers, and a
/// disposed AsyncNotifier setting state after the await would throw.
final authControllerProvider =
    AsyncNotifierProvider<AuthController, void>(AuthController.new);

class AuthController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  /// Trigger Google sign-in; on failure the error is stored in [state].
  Future<void> signInWithGoogle() async {
    state = const AsyncLoading();
    final result = await ref
        .read(telemetryServiceProvider)
        .track('auth.signIn', () => ref.read(authServiceProvider).signInWithGoogle());
    if (result.isSuccess) {
      // Register the user in the shared metrics registry (best-effort).
      unawaited(ref.read(usageMetricsServiceProvider).registerUser());
    }
    state = result.fold(
      (_) => const AsyncData(null),
      (failure) => AsyncError(failure, StackTrace.current),
    );
  }

  /// Sign out of Google and Firebase.
  Future<void> signOut() async {
    state = const AsyncLoading();
    final result = await ref
        .read(telemetryServiceProvider)
        .track('auth.signOut', () => ref.read(authServiceProvider).signOut());
    state = result.fold(
      (_) => const AsyncData(null),
      (failure) => AsyncError(failure, StackTrace.current),
    );
  }
}

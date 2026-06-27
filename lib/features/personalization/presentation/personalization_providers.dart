/// Purpose: Riverpod wiring for personalization (profile + memory).
/// Responsibilities: Expose the store and the current user's profile.
/// Dependencies: flutter_riverpod, google_providers (firebaseAuth), auth state.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/google_providers.dart';
import '../../auth/presentation/auth_providers.dart';
import '../data/personalization_store.dart';
import '../domain/user_profile.dart';

final personalizationStoreProvider = Provider<PersonalizationStore>(
  (ref) => PersonalizationStore(ref.watch(firebaseAuthProvider)),
);

/// The signed-in user's onboarding profile (null = not onboarded yet).
/// Re-reads when the auth state changes.
final userProfileProvider = FutureProvider<UserProfile?>((ref) async {
  ref.watch(authStateProvider); // refresh on sign-in/out
  return ref.watch(personalizationStoreProvider).loadProfile();
});

/// Purpose: Riverpod wiring for the subscription state + actions.
/// Responsibilities: expose the current tier and subscribe/cancel.
/// Dependencies: flutter_riverpod, subscription store, auth state.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/presentation/auth_providers.dart';
import '../data/subscription_store.dart';
import '../domain/subscription.dart';

/// The signed-in user's active subscription tier. Re-reads on account change.
final subscriptionProvider =
    AsyncNotifierProvider<SubscriptionController, SubscriptionTier>(
        SubscriptionController.new);

class SubscriptionController extends AsyncNotifier<SubscriptionTier> {
  @override
  Future<SubscriptionTier> build() {
    ref.watch(authStateProvider);
    return ref.read(subscriptionStoreProvider).load();
  }

  /// Grants [tier]. (MVP: a mock purchase. Real Apple IAP will call this only
  /// after a verified transaction.)
  Future<void> subscribe(SubscriptionTier tier) async {
    state = AsyncData(tier);
    await ref.read(subscriptionStoreProvider).save(tier);
  }

  Future<void> cancel() => subscribe(SubscriptionTier.none);
}

/// Convenience: is the current user on a paid plan (synchronously, best-effort)?
extension SubscriptionRefX on Ref {
  bool get isSubscribed =>
      (read(subscriptionProvider).valueOrNull ?? SubscriptionTier.none)
          .unlocksAi;
}

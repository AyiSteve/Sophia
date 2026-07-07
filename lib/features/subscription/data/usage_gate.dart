/// Purpose: The single gate every Claude entry point checks before calling the
/// API — is the user subscribed, and within their daily token allowance?
/// Responsibilities: evaluate subscription + daily usage; record tokens used.
/// Dependencies: subscription + daily-usage stores.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/subscription.dart';
import 'daily_usage_store.dart';
import 'subscription_store.dart';

/// Why a Claude call is (not) allowed right now.
enum UsageBlock { ok, notSubscribed, dailyLimit }

final usageGateProvider = Provider<UsageGate>((ref) => UsageGate(ref));

class UsageGate {
  UsageGate(this._ref);

  final Ref _ref;

  Future<UsageBlock> check() async {
    final tier = await _ref.read(subscriptionStoreProvider).load();
    if (!tier.unlocksAi) return UsageBlock.notSubscribed;
    final limit = tier.dailyTokenLimit;
    if (limit != null) {
      final used = await _ref.read(dailyUsageStoreProvider).todayTokens();
      if (used >= limit) return UsageBlock.dailyLimit;
    }
    return UsageBlock.ok;
  }

  /// Record tokens spent against today's allowance.
  Future<void> record(int tokens) =>
      _ref.read(dailyUsageStoreProvider).add(tokens);
}

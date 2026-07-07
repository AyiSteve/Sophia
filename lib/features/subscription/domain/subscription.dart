/// Purpose: Sophie's subscription tiers. The free tier can use the non-AI app
/// (calendar, mail, tasks, docs, archive views); Pro/Max unlock the chat and all
/// Claude-powered features.
/// Responsibilities: name the tiers + their pricing + what they unlock.
/// Dependencies: none (pure Dart).
library;

enum SubscriptionTier { none, pro, max, unlimited }

extension SubscriptionTierX on SubscriptionTier {
  String get label => switch (this) {
        SubscriptionTier.none => 'Free',
        SubscriptionTier.pro => 'Pro',
        SubscriptionTier.max => 'Max',
        SubscriptionTier.unlimited => 'Unlimited',
      };

  String get priceLabel => switch (this) {
        SubscriptionTier.none => '\$0',
        SubscriptionTier.pro => '\$10/mo',
        SubscriptionTier.max => '\$20/mo',
        SubscriptionTier.unlimited => '\$40/mo',
      };

  /// True for any paid tier — unlocks chat + Claude features.
  bool get unlocksAi => this != SubscriptionTier.none;

  /// Daily Claude token allowance (input + output). null = unlimited.
  int? get dailyTokenLimit => switch (this) {
        SubscriptionTier.none => 0,
        SubscriptionTier.pro => 100000,
        SubscriptionTier.max => 500000,
        SubscriptionTier.unlimited => null,
      };

  /// Human label for the allowance (for the paywall).
  String get dailyLimitLabel => switch (this) {
        SubscriptionTier.none => 'No AI access',
        SubscriptionTier.pro => '100K tokens/day',
        SubscriptionTier.max => '500K tokens/day',
        SubscriptionTier.unlimited => 'Unlimited tokens',
      };
}

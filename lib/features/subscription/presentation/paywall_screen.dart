/// Purpose: Paywall — choose Pro ($10) or Max ($20) to unlock Sophie's chat and
/// Claude-powered features. Shown when a free user tries to use the AI.
/// Responsibilities: present the plans; grant the chosen tier on subscribe.
/// NOTE: the purchase is mocked for now; real Apple In-App Purchase plugs into
/// `subscribe()` later (see SETUP — App Store Connect products).
/// Dependencies: flutter, flutter_riverpod, subscription providers.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/result/result.dart';
import '../data/stripe_checkout.dart';
import '../domain/subscription.dart';
import 'subscription_providers.dart';

Future<void> openPaywall(BuildContext context) {
  return Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => const PaywallScreen(), fullscreenDialog: true),
  );
}

class PaywallScreen extends ConsumerWidget {
  const PaywallScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current =
        ref.watch(subscriptionProvider).valueOrNull ?? SubscriptionTier.none;

    return Scaffold(
      appBar: AppBar(title: const Text('Unlock Sophie')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          const SizedBox(height: 8),
          Text('Subscribe to use Sophie',
              style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 6),
          const Text(
              'Chat and every Claude-powered feature — daily report, email '
              'triage, drafting, and assistant actions — need a plan.'),
          const SizedBox(height: 20),
          _PlanCard(
            tier: SubscriptionTier.pro,
            current: current,
            highlight: false,
            features: [
              SubscriptionTier.pro.dailyLimitLabel,
              'Sophie chat & AI assistant',
              'Daily report & email triage',
            ],
          ),
          const SizedBox(height: 14),
          _PlanCard(
            tier: SubscriptionTier.max,
            current: current,
            highlight: true,
            features: [
              SubscriptionTier.max.dailyLimitLabel,
              'Everything in Pro',
              'Most capable model for complex tasks',
            ],
          ),
          const SizedBox(height: 14),
          _PlanCard(
            tier: SubscriptionTier.unlimited,
            current: current,
            highlight: false,
            features: [
              SubscriptionTier.unlimited.dailyLimitLabel,
              'No daily caps — chat as much as you want',
              'Best for power users & heavy automation',
            ],
          ),
          const SizedBox(height: 20),
          if (current != SubscriptionTier.none)
            Center(
              child: TextButton(
                onPressed: () =>
                    ref.read(subscriptionProvider.notifier).cancel(),
                child: const Text('Cancel subscription'),
              ),
            ),
          const SizedBox(height: 8),
          Text(
            ref.read(stripeCheckoutProvider).isAvailable
                ? 'Secure card payment via Stripe. Cancel anytime.'
                : 'Card billing isn\'t live yet — this is a dev preview that '
                    'unlocks instantly. Cancel anytime.',
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 11,
                color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _PlanCard extends ConsumerWidget {
  const _PlanCard({
    required this.tier,
    required this.current,
    required this.highlight,
    required this.features,
  });

  final SubscriptionTier tier;
  final SubscriptionTier current;
  final bool highlight;
  final List<String> features;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isCurrent = current == tier;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: highlight ? scheme.primaryContainer : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isCurrent ? scheme.primary : Colors.transparent,
          width: 2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(tier.label,
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.bold)),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(tier.priceLabel,
                    style: TextStyle(color: scheme.onSurfaceVariant)),
              ),
              const Spacer(),
              if (highlight)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text('Best value',
                      style:
                          TextStyle(color: scheme.onPrimary, fontSize: 11)),
                ),
            ],
          ),
          const SizedBox(height: 12),
          for (final f in features)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.check_circle,
                      size: 18, color: scheme.primary),
                  const SizedBox(width: 8),
                  Expanded(child: Text(f)),
                ],
              ),
            ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: isCurrent
                ? const OutlinedButton(
                    onPressed: null,
                    child: Text('Current plan'),
                  )
                : FilledButton(
                    onPressed: () => _subscribe(context, ref),
                    child: Text('Subscribe to ${tier.label} · ${tier.priceLabel}'),
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _subscribe(BuildContext context, WidgetRef ref) async {
    final checkout = ref.read(stripeCheckoutProvider);
    if (checkout.isAvailable) {
      // Real card checkout: open Stripe's hosted page; the webhook unlocks the
      // account once payment is confirmed.
      final result = await checkout.checkoutUrl(tier);
      if (!context.mounted) return;
      switch (result) {
        case Success(:final value):
          await launchUrl(Uri.parse(value),
              mode: LaunchMode.externalApplication);
          ref.invalidate(subscriptionProvider); // re-read after returning
          if (!context.mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text(
                  'Finish payment in your browser — Sophie unlocks once it\'s confirmed.')));
          Navigator.of(context).pop();
        case Err(:final failure):
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(failure.message)));
      }
      return;
    }

    // Dev mock (backend not deployed): grant the tier locally.
    await ref.read(subscriptionProvider.notifier).subscribe(tier);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('You\'re on ${tier.label}. Sophie is unlocked!')),
    );
    Navigator.of(context).pop();
  }
}

/// Purpose: Shared helper to open Sophie's full chat screen, gated by the
/// subscription paywall. Used from the Home dashboard and the Chat page.
/// Responsibilities: check the tier, show the paywall or push the chat.
/// Dependencies: flutter_riverpod, subscription providers, ChatView.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../subscription/domain/subscription.dart';
import '../../subscription/presentation/paywall_screen.dart';
import '../../subscription/presentation/subscription_providers.dart';
import 'chat_view.dart';

/// Opens the chat — but shows the paywall first if the user isn't subscribed.
void openChat(BuildContext context, WidgetRef ref) {
  final tier =
      ref.read(subscriptionProvider).valueOrNull ?? SubscriptionTier.none;
  if (!tier.unlocksAi) {
    openPaywall(context);
    return;
  }
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(title: const Text('Sophie')),
        body: const ChatView(),
      ),
    ),
  );
}

/// Purpose: "Hi {name}" header shown at the top of each tab's scrolling content
/// (it scrolls away with the page — it is NOT a locked app bar).
/// Responsibilities: resolve the user's first name and render the greeting.
/// Dependencies: flutter_riverpod, profile + auth providers.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/auth/presentation/auth_providers.dart';
import '../features/personalization/presentation/personalization_providers.dart';

class GreetingHeader extends ConsumerWidget {
  const GreetingHeader({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileName = ref.watch(userProfileProvider).valueOrNull?.name;
    final displayName = ref.watch(authStateProvider).valueOrNull?.displayName;
    final name = (profileName != null && profileName.isNotEmpty)
        ? profileName
        : (displayName?.split(' ').first ?? 'there');

    return Padding(
      // Below the status bar; right padding leaves room for the floating pill.
      padding: EdgeInsets.only(
        top: MediaQuery.of(context).padding.top + 10,
        right: 120,
        bottom: 12,
      ),
      child: Text(
        'Hi $name',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
      ),
    );
  }
}

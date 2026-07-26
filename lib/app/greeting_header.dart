/// Purpose: A fancy, time-aware greeting shown at the top of each tab's scrolling
/// content (it scrolls away — not a locked app bar).
/// Responsibilities: resolve the first name; render a "Good morning" line + a
/// gradient name.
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
    final scheme = Theme.of(context).colorScheme;
    final profileName = ref.watch(userProfileProvider).valueOrNull?.name;
    final displayName = ref.watch(authStateProvider).valueOrNull?.displayName;
    final name = (profileName != null && profileName.isNotEmpty)
        ? profileName
        : (displayName?.split(' ').first ?? 'there');

    final hour = DateTime.now().hour;
    final (greeting, icon) = switch (hour) {
      < 12 => ('Good morning', Icons.wb_twilight),
      < 17 => ('Good afternoon', Icons.wb_sunny_outlined),
      < 21 => ('Good evening', Icons.nights_stay_outlined),
      _ => ('Good night', Icons.nightlight_round),
    };

    return Padding(
      // Sit BELOW the floating nav pill (top-right) so a long name never runs
      // under it — the pill is now 4 tabs wide, so side-clearance isn't enough.
      padding: EdgeInsets.only(
        top: MediaQuery.of(context).padding.top + 52,
        right: 16,
        bottom: 14,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: scheme.primary),
              const SizedBox(width: 6),
              Text(
                greeting,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurfaceVariant,
                  letterSpacing: 0.2,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          // Gradient name — sky→sun (day) / star→gold (night).
          ShaderMask(
            shaderCallback: (bounds) => LinearGradient(
              colors: [scheme.secondary, scheme.primary],
            ).createShader(bounds),
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w800,
                color: Colors.white, // masked by the gradient
                height: 1.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

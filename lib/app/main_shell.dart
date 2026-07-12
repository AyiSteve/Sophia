/// Purpose: Authenticated app shell — a top bar greeting the user with a
/// Home / APP / Profile segmented nav, swapping between the dashboard, the
/// feature list, and the profile.
/// Responsibilities: own the selected tab; start the email monitor; register
/// the user in the metrics registry.
/// Dependencies: flutter, flutter_riverpod, home/app/profile views, auth.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/metrics/usage_metrics_service.dart';
import '../features/ai/data/email_monitor.dart';
import '../features/archive/data/share_receiver.dart';
import '../features/chat/presentation/chat_history_view.dart';
import '../features/home/presentation/app_list_view.dart';
import '../features/home/presentation/home_view.dart';
import '../features/profile/presentation/profile_view.dart';

enum _Tab { home, chat, app, profile }

class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key});

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  _Tab _tab = _Tab.home;
  EmailMonitor? _monitor;
  ShareReceiver? _shareReceiver;

  @override
  void initState() {
    super.initState();
    final monitor = ref.read(emailMonitorProvider);
    _monitor = monitor;
    monitor.start();
    // Save files/photos/videos shared into Sophie from other apps → Archive.
    final shareReceiver = ref.read(shareReceiverProvider);
    _shareReceiver = shareReceiver;
    unawaited(shareReceiver.start());
    unawaited(ref.read(usageMetricsServiceProvider).registerUser());
  }

  @override
  void dispose() {
    _monitor?.stop();
    _shareReceiver?.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // No app bar: each tab scrolls its own "Hi {name}" header; only the nav
    // pill floats (top-right, topmost layer).
    return Scaffold(
      body: Stack(
        children: [
          IndexedStack(
            index: _tab.index,
            children: const [
              HomeView(),
              ChatHistoryView(),
              AppListView(),
              ProfileView(),
            ],
          ),
          Positioned(
            top: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.only(top: 6, right: 12),
                child: _NavPill(
                    current: _tab, onSelect: (t) => setState(() => _tab = t)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact, floating segmented Home / APP / Profile switcher.
class _NavPill extends StatelessWidget {
  const _NavPill({required this.current, required this.onSelect});

  final _Tab current;
  final ValueChanged<_Tab> onSelect;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.18),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.all(3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (tab, label) in const [
            (_Tab.home, 'Home'),
            (_Tab.chat, 'Chat'),
            (_Tab.app, 'Menu'),
            (_Tab.profile, 'Profile'),
          ])
            GestureDetector(
              onTap: () => onSelect(tab),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: current == tab ? scheme.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight:
                        current == tab ? FontWeight.w600 : FontWeight.w500,
                    color: current == tab ? scheme.onPrimary : scheme.onSurface,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Purpose: Authenticated app shell — AppBar with hamburger, the navigation
/// drawer, and the selected destination body (default = chat assistant).
/// Responsibilities: Own the selected destination and swap the body.
/// Dependencies: flutter, feature views, AppDrawer/AppDestination.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/metrics/usage_metrics_service.dart';
import '../features/ai/data/email_monitor.dart';
import '../features/calendar/presentation/calendar_view.dart';
import '../features/chat/presentation/chat_view.dart';
import '../features/documents/presentation/documents_view.dart';
import '../features/gmail/presentation/gmail_view.dart';
import '../features/profile/presentation/profile_view.dart';
import '../features/tasks/presentation/tasks_view.dart';
import 'navigation/app_destination.dart';
import 'navigation/app_drawer.dart';

class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key});

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  AppDestination _current = AppDestination.assistant;
  EmailMonitor? _monitor;

  @override
  void initState() {
    super.initState();
    // Start watching email while the app is open (foreground monitoring).
    // Capture the monitor now — `ref` cannot be used in dispose().
    final monitor = ref.read(emailMonitorProvider);
    _monitor = monitor;
    monitor.start();
    // Record/refresh this user in the shared registry (best-effort) so returning
    // users are counted even without a fresh sign-in.
    unawaited(ref.read(usageMetricsServiceProvider).registerUser());
  }

  @override
  void dispose() {
    _monitor?.stop();
    super.dispose();
  }

  void _select(AppDestination destination) {
    setState(() => _current = destination);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_current.title)),
      drawer: AppDrawer(current: _current, onSelect: _select),
      // IndexedStack keeps each destination's state alive while switching.
      body: IndexedStack(
        index: _current.index,
        children: const [
          ChatView(),
          TasksView(),
          CalendarView(),
          DocumentsView(),
          GmailView(),
          ProfileView(),
        ],
      ),
    );
  }
}

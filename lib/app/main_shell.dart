/// Purpose: Authenticated app shell — a top bar greeting the user with a
/// Home / APP / Profile segmented nav, swapping between the dashboard, the
/// feature list, and the profile.
/// Responsibilities: own the selected tab; start the email monitor; register
/// the user in the metrics registry.
/// Dependencies: flutter, flutter_riverpod, home/app/profile views, auth.
library;

import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

import '../core/config/feature_flags.dart';
import '../core/metrics/usage_metrics_service.dart';
import '../features/ai/data/email_monitor.dart';
import '../features/notifications/data/notifications_service.dart';
import '../features/archive/data/share_receiver.dart';
import '../features/chat/presentation/chat_history_view.dart';
import '../features/home/presentation/today_view.dart';
import '../features/lifeitem/data/enrichment_pipeline.dart';
import '../features/lifeitem/presentation/library_view.dart';
import '../features/profile/presentation/profile_view.dart';

enum _Tab { today, library, chat, profile }

class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key});

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  _Tab _tab = _Tab.today;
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
    // Register for push so Sophie can notify when items are understood.
    unawaited(ref.read(notificationsServiceProvider).registerForPush());
    // Catch up on captures not yet understood (unless the server does it).
    if (!kServerSideEnrichment) {
      unawaited(ref.read(enrichmentPipelineProvider).enrichPending());
    }
  }

  @override
  void dispose() {
    _monitor?.stop();
    _shareReceiver?.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // When something is shared into Sophie, ask the user to Save or Cancel.
    ref.listen(pendingShareProvider, (_, next) {
      if (next != null && next.isNotEmpty) _promptSaveShare(next);
    });

    // No app bar: each tab scrolls its own "Hi {name}" header; only the nav
    // pill floats (top-right, topmost layer).
    return Scaffold(
      body: Stack(
        children: [
          IndexedStack(
            index: _tab.index,
            children: const [
              TodayView(),
              LibraryView(),
              ChatHistoryView(),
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

  /// Asks the user whether to save an incoming share. Save commits it (media →
  /// Archive, link → summarized into the Saved Links doc); Cancel discards it.
  Future<void> _promptSaveShare(List<SharedMediaFile> files) async {
    final receiver = _shareReceiver;
    if (receiver == null) return;
    final isLink = files.every((f) =>
        f.type == SharedMediaType.url || f.type == SharedMediaType.text);
    final save = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Save to Sophie?'),
        content: Text(isLink
            ? 'You shared ${_describeShare(files)}. Sophie will read it and save '
                'a summary to your notes.'
            : 'You shared ${_describeShare(files)}. Save it to your Archive?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (save == true) {
      await receiver.commit(files);
    } else {
      receiver.discard();
    }
  }

  /// A short human description of a shared batch (e.g. "a photo", "a link from
  /// tiktok.com", "3 items").
  String _describeShare(List<SharedMediaFile> files) {
    final links = files
        .where((f) =>
            f.type == SharedMediaType.url || f.type == SharedMediaType.text)
        .toList();
    final media = files.length - links.length;
    if (media == 0 && links.isNotEmpty) {
      if (links.length == 1) {
        final host =
            Uri.tryParse(links.first.path.trim())?.host.replaceFirst('www.', '');
        return (host != null && host.isNotEmpty) ? 'a link from $host' : 'a link';
      }
      return '${links.length} links';
    }
    if (files.length == 1) {
      return switch (files.first.type) {
        SharedMediaType.image => 'a photo',
        SharedMediaType.video => 'a video',
        _ => 'a file',
      };
    }
    return '${files.length} items';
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
    // Frosted-glass pill floating over the content.
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          decoration: BoxDecoration(
            color: scheme.surface.withOpacity(0.62),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: scheme.outlineVariant.withOpacity(0.5)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.14),
                blurRadius: 12,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          padding: const EdgeInsets.all(4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (tab, label) in const [
                (_Tab.today, 'Today'),
                (_Tab.library, 'Library'),
                (_Tab.chat, 'Chat'),
                (_Tab.profile, 'Profile'),
              ])
                GestureDetector(
                  onTap: () => onSelect(tab),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOut,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                    decoration: BoxDecoration(
                      gradient: current == tab
                          ? LinearGradient(
                              colors: [scheme.primary, scheme.secondary])
                          : null,
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: current == tab
                          ? [
                              BoxShadow(
                                color: scheme.primary.withOpacity(0.35),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ]
                          : null,
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: current == tab
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color:
                            current == tab ? scheme.onPrimary : scheme.onSurface,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

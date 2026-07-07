/// Purpose: The "Home" tab — a dashboard with a daily report, topic chips, a
/// preview of recent Sophie notifications + files, and a "Type to Start" entry
/// into the full chat.
/// Responsibilities: compose the dashboard from existing data (calendar agenda,
/// archive, chat); route into chat / archive.
/// Dependencies: flutter_riverpod, calendar/archive/chat providers.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/greeting_header.dart';
import '../../../core/datetime/date_formatting.dart';
import '../../archive/domain/archive_item.dart';
import '../../archive/presentation/archive_providers.dart';
import '../../archive/presentation/archive_view.dart';
import '../../chat/domain/conversation.dart';
import '../../chat/presentation/chat_view.dart';
import '../../chat/presentation/conversation_providers.dart';
import '../../subscription/domain/subscription.dart';
import '../../subscription/presentation/paywall_screen.dart';
import '../../subscription/presentation/subscription_providers.dart';
import '../data/daily_report_service.dart';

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

class HomeView extends ConsumerWidget {
  const HomeView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Stack(
      children: [
        // Scrolling dashboard — extra bottom padding so the last content can
        // scroll clear of the floating button.
        ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
          children: const [
            GreetingHeader(),
            _DailyReportCard(),
            SizedBox(height: 20),
            _TopicChips(),
            SizedBox(height: 12),
            _TopicChatsPanel(),
          ],
        ),
        // Floating "Type to start" — topmost layer, no background block.
        const Align(
          alignment: Alignment.bottomCenter,
          child: _StartButton(),
        ),
      ],
    );
  }
}

/// Floating button over the Home content (no surrounding bar): starts a fresh
/// chat in the currently selected topic.
class _StartButton extends ConsumerWidget {
  const _StartButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: SizedBox(
          height: 56,
          child: FilledButton.icon(
            onPressed: () => _startNewChat(context, ref),
            icon: const Icon(Icons.chat_bubble_outline),
            label: const Text('Type to start',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            style: FilledButton.styleFrom(
              elevation: 6,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(28)),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _startNewChat(BuildContext context, WidgetRef ref) async {
    // Ask the user to name the new chat, then create + save it.
    final name = await showDialog<String>(
      context: context,
      builder: (_) => const _NameDialog(
        title: 'Name this chat',
        label: 'Chat name',
        hint: 'e.g. Budget questions',
        action: 'Start',
      ),
    );
    if (name == null) return; // cancelled
    final topic = ref.read(currentTopicProvider);
    final conv = await ref.read(conversationsProvider.notifier).create(
          topic: topic,
          title: name.trim().isEmpty ? null : name.trim(),
        );
    ref.read(currentConversationIdProvider.notifier).state = conv.id;
    if (context.mounted) openChat(context, ref);
  }
}

class _DailyReportCard extends ConsumerWidget {
  const _DailyReportCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final tier =
        ref.watch(subscriptionProvider).valueOrNull ?? SubscriptionTier.none;
    final subscribed = tier.unlocksAi;
    // Only generate (and bill) the report for subscribers.
    final reportAsync =
        subscribed ? ref.watch(dailyReportProvider) : null;

    return GestureDetector(
      onTap: () => openChat(context, ref),
      child: Container(
        constraints: const BoxConstraints(minHeight: 180),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [scheme.primary, scheme.tertiary],
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(Icons.insights, color: scheme.onPrimary),
                const SizedBox(width: 8),
                Text('Daily Report',
                    style: TextStyle(
                        color: scheme.onPrimary,
                        fontSize: 22,
                        fontWeight: FontWeight.bold)),
                const Spacer(),
                if (subscribed)
                  IconButton(
                    tooltip: 'Refresh',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.refresh, color: scheme.onPrimary, size: 20),
                    onPressed: (reportAsync?.isLoading ?? false)
                        ? null
                        : () => ref.invalidate(dailyReportProvider),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            if (!subscribed)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Your AI daily briefing — calendar + email, prioritized.',
                        style: TextStyle(
                            color: scheme.onPrimary.withOpacity(0.95),
                            fontSize: 15)),
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      onPressed: () => openPaywall(context),
                      icon: const Icon(Icons.lock_open),
                      label: const Text('Subscribe to unlock'),
                      style: FilledButton.styleFrom(
                        backgroundColor: scheme.onPrimary,
                        foregroundColor: scheme.primary,
                      ),
                    ),
                  ],
                ),
              )
            else
              reportAsync!.when(
              loading: () => Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Row(
                  children: [
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: scheme.onPrimary),
                    ),
                    const SizedBox(width: 12),
                    Text('Sophie is reviewing your day…',
                        style: TextStyle(color: scheme.onPrimary)),
                  ],
                ),
              ),
              error: (_, __) => Text(
                'Could not build your briefing right now. Tap refresh to retry.',
                style: TextStyle(color: scheme.onPrimary),
              ),
              data: (report) => Text(
                report,
                style: TextStyle(
                    color: scheme.onPrimary.withOpacity(0.95),
                    fontSize: 15,
                    height: 1.45),
              ),
            ),
            const SizedBox(height: 12),
            Text('Tap to chat with Sophie about your day →',
                style: TextStyle(
                    color: scheme.onPrimary.withOpacity(0.85), fontSize: 13)),
          ],
        ),
      ),
    );
  }
}

/// Topic categories. Selecting one filters the panel below to that topic's
/// chats; "New" creates a new topic (with its first chat).
class _TopicChips extends ConsumerWidget {
  const _TopicChips();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final topics = ref.watch(topicsProvider);
    final current = ref.watch(currentTopicProvider);
    // Always show the selected topic even if it has no chats yet.
    final all = [if (!topics.contains(current)) current, ...topics];

    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final t in all)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(t),
                selected: t == current,
                onSelected: (_) =>
                    ref.read(currentTopicProvider.notifier).state = t,
              ),
            ),
          ActionChip(
            avatar: const Icon(Icons.add, size: 18),
            label: const Text('New'),
            onPressed: () => _newTopic(context, ref),
          ),
        ],
      ),
    );
  }

  Future<void> _newTopic(BuildContext context, WidgetRef ref) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => const _NameDialog(
        title: 'New topic',
        label: 'Topic name',
        hint: 'e.g. Trip planning',
        action: 'Create',
      ),
    );
    if (name == null || name.trim().isEmpty) return;
    ref.read(currentTopicProvider.notifier).state = name.trim();
    // Seed the new topic with its first chat and open it.
    final conv = await ref
        .read(conversationsProvider.notifier)
        .create(topic: name.trim(), title: 'Chat 1');
    ref.read(currentConversationIdProvider.notifier).state = conv.id;
    if (context.mounted) openChat(context, ref);
  }
}

/// Reusable single-field name prompt. Returns the text on confirm, null on cancel.
class _NameDialog extends StatefulWidget {
  const _NameDialog({
    required this.title,
    required this.label,
    required this.hint,
    required this.action,
  });

  final String title;
  final String label;
  final String hint;
  final String action;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          labelText: widget.label,
          hintText: widget.hint,
          border: const OutlineInputBorder(),
        ),
        onSubmitted: (v) => Navigator.of(context).pop(v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: Text(widget.action),
        ),
      ],
    );
  }
}

/// The selected topic's panel: its chats (resume any) + related files.
class _TopicChatsPanel extends ConsumerWidget {
  const _TopicChatsPanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final topic = ref.watch(currentTopicProvider);
    final convos = ref.watch(conversationsProvider).valueOrNull ?? const [];
    final chats = convos.where((c) => c.topic == topic).toList();
    final archiveAsync = ref.watch(archiveListProvider);

    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: Row(
              children: [
                Icon(Icons.auto_awesome, size: 18, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('$topic · chats',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
                Text('${chats.length}',
                    style: TextStyle(color: scheme.onSurfaceVariant)),
              ],
            ),
          ),
          // Chats in this topic (tap to resume).
          if (chats.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Text('No chats yet — tap "Type to start" below.',
                  style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13)),
            )
          else
            for (final c in chats.take(4)) _chatRow(context, ref, c, scheme),
          const Divider(height: 1, indent: 16, endIndent: 16),
          // Files related to this topic.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  backgroundColor: const Color(0xFF34A853).withOpacity(0.15),
                  child: const Icon(Icons.folder_special,
                      color: Color(0xFF34A853), size: 20),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 4, bottom: 6),
                        child: Text(topic == kDefaultTopic
                            ? 'Recent files'
                            : 'Files for "$topic"'),
                      ),
                      archiveAsync.when(
                        loading: () => const SizedBox.shrink(),
                        error: (_, __) => const Text('—'),
                        data: (items) {
                          final related = _relatedFiles(items, topic);
                          return related.isEmpty
                              ? Text('No files saved yet.',
                                  style: TextStyle(
                                      color: scheme.onSurfaceVariant,
                                      fontSize: 13))
                              : Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    for (final item in related)
                                      _FileChip(item: item),
                                  ],
                                );
                        },
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => Scaffold(
                        appBar: AppBar(title: const Text('Archive')),
                        body: const ArchiveView(),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// One chat row. Swipe left to delete (the default "General" chat is kept).
  Widget _chatRow(BuildContext context, WidgetRef ref, Conversation c,
      ColorScheme scheme) {
    final tile = ListTile(
      dense: true,
      leading: CircleAvatar(
        radius: 16,
        backgroundColor: scheme.primaryContainer,
        child: Icon(Icons.chat_bubble_outline,
            color: scheme.onPrimaryContainer, size: 18),
      ),
      title: Text(c.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text('Updated ${c.updatedAt.mediumDate}'),
      trailing: const Icon(Icons.chevron_right, size: 20),
      onTap: () {
        ref.read(currentConversationIdProvider.notifier).state = c.id;
        openChat(context, ref);
      },
    );

    // The default General chat can't be deleted.
    if (c.id == kDefaultConversationId) return tile;

    return Dismissible(
      key: ValueKey(c.id),
      direction: DismissDirection.endToStart,
      background: Container(
        color: scheme.errorContainer,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: Icon(Icons.delete_outline, color: scheme.onErrorContainer),
      ),
      onDismissed: (_) {
        ref.read(conversationsProvider.notifier).delete(c.id);
        // If we deleted the open chat, fall back to the default.
        if (ref.read(currentConversationIdProvider) == c.id) {
          ref.read(currentConversationIdProvider.notifier).state = null;
        }
      },
      child: tile,
    );
  }

  /// A SORTED VIEW over the single archive (one Drive folder) — files whose
  /// name relates to the topic name surface first, then the rest by recency.
  /// This never creates a per-topic folder; it just reorders what's shown.
  List<ArchiveItem> _relatedFiles(List<ArchiveItem> items, String topic) {
    if (topic == kDefaultTopic || items.isEmpty) return items.take(4).toList();
    final words = topic
        .toLowerCase()
        .split(RegExp(r'[^a-z0-9]+'))
        .where((w) => w.length > 3)
        .toList();
    if (words.isEmpty) return items.take(4).toList();
    bool related(ArchiveItem i) => words.any(i.name.toLowerCase().contains);
    final sorted = [...items]..sort((a, b) {
        final ra = related(a) ? 0 : 1;
        final rb = related(b) ? 0 : 1;
        if (ra != rb) return ra - rb; // topic-related first
        return b.createdAt.compareTo(a.createdAt); // then newest
      });
    return sorted.take(4).toList();
  }
}

class _FileChip extends StatelessWidget {
  const _FileChip({required this.item});

  final ArchiveItem item;

  @override
  Widget build(BuildContext context) {
    final icon = switch (item.kind) {
      ArchiveKind.image => Icons.image,
      ArchiveKind.video => Icons.movie,
      ArchiveKind.file => Icons.insert_drive_file,
    };
    return Chip(
      avatar: Icon(icon, size: 16),
      label: Text(item.name,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12)),
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
    );
  }
}

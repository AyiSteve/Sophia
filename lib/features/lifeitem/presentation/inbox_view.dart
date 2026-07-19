/// Purpose: The "Inbox" — where everything the user sends to Sophie lands. Phase
/// 1 shows captured LifeItems newest-first with a quick "Send to Sophie" capture
/// (paste a link or jot a note); later phases add AI summaries, connections and
/// suggested actions.
/// Responsibilities: list LifeItems; capture a link/note; delete.
/// Dependencies: flutter_riverpod, life item providers.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/greeting_header.dart';
import '../../../core/datetime/date_formatting.dart';
import '../domain/life_item.dart';
import 'life_item_detail.dart';
import 'life_item_providers.dart';

class InboxView extends ConsumerWidget {
  const InboxView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final itemsAsync = ref.watch(lifeItemsProvider);

    return Stack(
      children: [
        ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
          children: [
            const GreetingHeader(),
            Row(
              children: [
                const Expanded(
                  child: Text('Inbox',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                ),
                Text(
                  itemsAsync.valueOrNull?.isNotEmpty == true
                      ? '${itemsAsync.value!.length}'
                      : '',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text('Everything you send to Sophie lands here.',
                style: TextStyle(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 12),
            itemsAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.only(top: 40),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (_, __) => const Padding(
                padding: EdgeInsets.only(top: 40),
                child: Center(child: Text('Could not load your inbox.')),
              ),
              data: (items) => items.isEmpty
                  ? _empty(scheme)
                  : Column(
                      children: [
                        for (final item in items)
                          _ItemCard(item: item),
                      ],
                    ),
            ),
          ],
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: _CaptureButton(),
        ),
      ],
    );
  }

  Widget _empty(ColorScheme scheme) => Padding(
        padding: const EdgeInsets.only(top: 48),
        child: Column(
          children: [
            Icon(Icons.inbox_outlined, size: 48, color: scheme.onSurfaceVariant),
            const SizedBox(height: 12),
            Text('Nothing here yet',
                style: TextStyle(
                    fontWeight: FontWeight.w600, color: scheme.onSurfaceVariant)),
            const SizedBox(height: 6),
            Text('Share a link, photo, or note to Sophie — or tap "Send to '
                'Sophie" below.',
                textAlign: TextAlign.center,
                style: TextStyle(color: scheme.onSurfaceVariant)),
          ],
        ),
      );
}

class _ItemCard extends ConsumerWidget {
  const _ItemCard({required this.item});
  final LifeItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final subtitle = item.summary?.trim().isNotEmpty == true
        ? item.summary!.trim()
        : (item.sourceUrl ?? 'Captured ${item.createdAt.mediumDate}');

    return Dismissible(
      key: ValueKey(item.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: scheme.errorContainer,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Icon(Icons.delete_outline, color: scheme.onErrorContainer),
      ),
      onDismissed: (_) => ref.read(captureActionsProvider).delete(item.id),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 8,
                offset: const Offset(0, 2)),
          ],
        ),
        child: ListTile(
          leading: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [scheme.primary, scheme.secondary],
              ),
              shape: BoxShape.circle,
            ),
            child: Icon(_iconFor(item.kind), color: scheme.onPrimary, size: 20),
          ),
          title: Text(item.title,
              maxLines: 2, overflow: TextOverflow.ellipsis),
          subtitle: Text(subtitle,
              maxLines: 2, overflow: TextOverflow.ellipsis),
          trailing: item.status == LifeItemStatus.enriching
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.chevron_right),
          onTap: () => openLifeItem(context, item.id),
        ),
      ),
    );
  }

  IconData _iconFor(LifeItemKind kind) => switch (kind) {
        LifeItemKind.link => Icons.link,
        LifeItemKind.video => Icons.play_circle_outline,
        LifeItemKind.product => Icons.shopping_bag_outlined,
        LifeItemKind.pdf => Icons.picture_as_pdf_outlined,
        LifeItemKind.image => Icons.image_outlined,
        LifeItemKind.screenshot => Icons.crop_original,
        LifeItemKind.voice => Icons.mic_none,
        LifeItemKind.email => Icons.mail_outline,
        LifeItemKind.event => Icons.event,
        LifeItemKind.document => Icons.description_outlined,
        LifeItemKind.recipe => Icons.restaurant_menu,
        LifeItemKind.article => Icons.article_outlined,
        LifeItemKind.place => Icons.place_outlined,
        LifeItemKind.file => Icons.insert_drive_file_outlined,
        LifeItemKind.note => Icons.sticky_note_2_outlined,
      };
}

/// Floating "Send to Sophie" — capture a pasted link or a quick note.
class _CaptureButton extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(28),
            onTap: () => _capture(context, ref),
            child: Ink(
              height: 56,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                    colors: [scheme.primary, scheme.secondary]),
                borderRadius: BorderRadius.circular(28),
                boxShadow: [
                  BoxShadow(
                      color: scheme.primary.withOpacity(0.45),
                      blurRadius: 18,
                      offset: const Offset(0, 6)),
                ],
              ),
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add, color: scheme.onPrimary, size: 22),
                    const SizedBox(width: 8),
                    Text('Send to Sophie',
                        style: TextStyle(
                            color: scheme.onPrimary,
                            fontSize: 17,
                            fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _capture(BuildContext context, WidgetRef ref) async {
    final controller = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Send to Sophie'),
        content: TextField(
          controller: controller,
          autofocus: true,
          minLines: 1,
          maxLines: 4,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            hintText: 'Paste a link or jot a note…',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, controller.text),
              child: const Text('Save')),
        ],
      ),
    );
    final text = value?.trim();
    if (text == null || text.isEmpty) return;
    final looksLikeUrl = RegExp(r'^https?://').hasMatch(text);
    final actions = ref.read(captureActionsProvider);
    if (looksLikeUrl) {
      await actions.captureLink(text);
    } else {
      await actions.captureNote(text);
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Saved to Sophie.')));
    }
  }
}

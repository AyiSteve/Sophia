/// Purpose: A LifeItem's full view — what Sophie understood (summary, key
/// points, tags, people, places), what it connects to (life areas, plans), and
/// the suggested actions the user can turn into real tasks/events/docs with one
/// tap. Reactively reflects enrichment + materialization.
/// Responsibilities: render an item; run/dismiss suggested actions; delete.
/// Dependencies: flutter_riverpod, life item + plan providers, url_launcher.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../plans/presentation/plan_providers.dart';
import '../../plans/presentation/plan_view.dart';
import '../data/action_materializer.dart';
import '../data/capture_service.dart';
import '../domain/life_item.dart';
import 'life_item_providers.dart';

void openLifeItem(BuildContext context, String itemId) {
  Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => _LifeItemScaffold(itemId: itemId)),
  );
}

class _LifeItemScaffold extends ConsumerWidget {
  const _LifeItemScaffold({required this.itemId});
  final String itemId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(lifeItemsProvider).valueOrNull ?? const <LifeItem>[];
    final match = items.where((i) => i.id == itemId).toList();
    final item = match.isEmpty ? null : match.first;
    return Scaffold(
      appBar: AppBar(title: Text(item != null ? kindLabel(item.kind) : 'Item')),
      body: item == null
          ? const Center(child: Text('This item is no longer available.'))
          : _Detail(item: item),
    );
  }
}

class _Detail extends ConsumerStatefulWidget {
  const _Detail({required this.item});
  final LifeItem item;

  @override
  ConsumerState<_Detail> createState() => _DetailState();
}

class _DetailState extends ConsumerState<_Detail> {
  bool _busy = false;
  LifeItem get item => widget.item;

  IconData _kindIcon(LifeItemKind kind) => switch (kind) {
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

  /// The Drive view link of the first attachment stored in Drive, if any.
  String? get _driveLink {
    for (final a in item.attachments) {
      final l = a['driveLink'];
      if (l != null && l.toString().isNotEmpty) return l.toString();
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final plans = ref.watch(plansProvider).valueOrNull ?? const [];
    final linkedPlans =
        plans.where((p) => item.projectIds.contains(p.id)).toList();
    final open = [
      for (var i = 0; i < item.suggestedActions.length; i++)
        if ((item.suggestedActions[i]['status'] ?? 'suggested') == 'suggested')
          i,
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        // Gradient hero header — kind badge + title + source.
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                scheme.primary.withOpacity(0.14),
                scheme.secondary.withOpacity(0.14),
              ],
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [scheme.primary, scheme.secondary],
                  ),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                        color: scheme.primary.withOpacity(0.35),
                        blurRadius: 8,
                        offset: const Offset(0, 2)),
                  ],
                ),
                child: Icon(_kindIcon(item.kind), color: scheme.onPrimary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.title,
                        style: const TextStyle(
                            fontSize: 19, fontWeight: FontWeight.w800, height: 1.2)),
                    if (item.sourceUrl != null && item.sourceUrl!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      GestureDetector(
                        onTap: () => launchUrl(Uri.parse(item.sourceUrl!),
                            mode: LaunchMode.externalApplication),
                        child: Text(item.sourceUrl!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 13,
                                color: scheme.primary,
                                decoration: TextDecoration.underline)),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        if (_driveLink != null) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: () => launchUrl(Uri.parse(_driveLink!),
                  mode: LaunchMode.externalApplication),
              icon: const Icon(Icons.drive_folder_upload, size: 18),
              label: const Text('Open in Drive'),
            ),
          ),
          const SizedBox(height: 12),
        ],

        if (item.status == LifeItemStatus.enriching)
          Row(children: [
            const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: 10),
            Text('Sophie is reading this…',
                style: TextStyle(color: scheme.onSurfaceVariant)),
          ]),

        if (item.summary != null && item.summary!.isNotEmpty) ...[
          Text(item.summary!, style: const TextStyle(fontSize: 15, height: 1.4)),
          const SizedBox(height: 12),
        ],

        if (item.keyPoints.isNotEmpty) ...[
          for (final k in item.keyPoints)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('•  ', style: TextStyle(color: scheme.primary)),
                Expanded(child: Text(k)),
              ]),
            ),
          const SizedBox(height: 8),
        ],

        _chips('Areas', item.lifeAreas, scheme.primaryContainer, scheme.onPrimaryContainer),
        _chips('Tags', item.tags, scheme.surfaceContainerHigh, scheme.onSurface),
        _chips('People', item.people, scheme.surfaceContainerHigh, scheme.onSurface),
        _chips('Places', item.locations, scheme.surfaceContainerHigh, scheme.onSurface),

        if (linkedPlans.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('Connected plans',
              style: TextStyle(fontWeight: FontWeight.w700, color: scheme.onSurface)),
          const SizedBox(height: 6),
          for (final p in linkedPlans)
            Card(
              elevation: 0,
              color: scheme.surfaceContainerHighest,
              child: ListTile(
                leading: Icon(Icons.flag, color: scheme.primary),
                title: Text(p.title),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => openPlan(context, p.id),
              ),
            ),
        ],

        if (open.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('Suggested actions',
              style: TextStyle(fontWeight: FontWeight.w700, color: scheme.onSurface)),
          const SizedBox(height: 6),
          for (final i in open) _actionTile(i, scheme),
        ],

        const SizedBox(height: 24),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _busy ? null : _delete,
            icon: Icon(Icons.delete_outline, size: 18, color: scheme.error),
            label: Text('Delete', style: TextStyle(color: scheme.error)),
          ),
        ),
      ],
    );
  }

  Widget _chips(String label, List<String> values, Color bg, Color fg) {
    if (values.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final v in values)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration:
                      BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
                  child: Text(v, style: TextStyle(fontSize: 12, color: fg)),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _actionTile(int index, ColorScheme scheme) {
    final a = item.suggestedActions[index];
    final type = (a['type'] ?? '').toString();
    final icon = switch (type) {
      'event' => Icons.event_available,
      'doc' => Icons.description,
      'reminder' => Icons.notifications_active_outlined,
      _ => Icons.check_circle_outline,
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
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
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [scheme.primary, scheme.secondary]),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: scheme.onPrimary, size: 19),
        ),
        title: Text((a['label'] ?? '').toString(),
            style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(type, style: TextStyle(color: scheme.onSurfaceVariant)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            FilledButton.tonal(
              onPressed: _busy ? null : () => _run(index),
              style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 14)),
              child: const Text('Add'),
            ),
            IconButton(
              icon: const Icon(Icons.close, size: 18),
              onPressed: _busy ? null : () => _dismiss(index),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _run(int index) async {
    setState(() => _busy = true);
    final result =
        await ref.read(actionMaterializerProvider).materialize(item, index);
    if (!mounted) return;
    setState(() => _busy = false);
    final failure = result.failureOrNull;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(failure?.message ?? 'Added to your ${item.suggestedActions[index]['type']}s.')));
  }

  Future<void> _dismiss(int index) async {
    setState(() => _busy = true);
    await ref.read(actionMaterializerProvider).dismiss(item, index);
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _delete() async {
    await ref.read(captureActionsProvider).delete(item.id);
    if (mounted) Navigator.of(context).pop();
  }
}

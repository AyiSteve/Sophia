/// Purpose: The "Library" — everything the user has sent to Sophie, browsable by
/// Life Area and search. Life Areas are first-class here (chips with counts).
/// Sophie's Google tools (Calendar/Gmail/Tasks/Docs/Archive) are reachable from
/// the top, so the old "Menu" grab-bag folds into one place.
/// Responsibilities: filter LifeItems by area + query; open an item; open tools.
/// Dependencies: flutter_riverpod, life item providers, app list (tools).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/greeting_header.dart';
import '../../home/presentation/app_list_view.dart';
import '../domain/life_item.dart';
import 'life_item_detail.dart';
import 'life_item_providers.dart';
import 'send_to_sophie_button.dart';

class LibraryView extends ConsumerStatefulWidget {
  const LibraryView({super.key});

  @override
  ConsumerState<LibraryView> createState() => _LibraryViewState();
}

class _LibraryViewState extends ConsumerState<LibraryView> {
  String _query = '';
  String? _area; // selected life area, or null = all
  bool _newOnly = false; // "New" = recently captured (inbox role)

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final items = ref.watch(lifeItemsProvider).valueOrNull ?? const <LifeItem>[];

    // Life areas present, with counts (first-class).
    final counts = <String, int>{};
    for (final i in items) {
      for (final a in i.lifeAreas) {
        counts[a] = (counts[a] ?? 0) + 1;
      }
    }
    final areas = counts.keys.toList()
      ..sort((a, b) => counts[b]!.compareTo(counts[a]!));

    final q = _query.trim().toLowerCase();
    final cutoff = DateTime.now().subtract(const Duration(days: 3));
    final filtered = items.where((i) {
      if (_newOnly && i.createdAt.isBefore(cutoff)) return false;
      if (_area != null && !i.lifeAreas.contains(_area)) return false;
      if (q.isEmpty) return true;
      return i.title.toLowerCase().contains(q) ||
          (i.summary ?? '').toLowerCase().contains(q) ||
          i.tags.any((t) => t.toLowerCase().contains(q));
    }).toList();

    return Stack(children: [
      ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
      children: [
        const GreetingHeader(),
        const Text('Library',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),

        // Search.
        TextField(
          onChanged: (v) => setState(() => _query = v),
          decoration: InputDecoration(
            hintText: 'Search everything',
            prefixIcon: const Icon(Icons.search),
            filled: true,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
            contentPadding: EdgeInsets.zero,
          ),
        ),
        const SizedBox(height: 12),

        // Sophie's tools (folded-in Menu).
        Align(
          alignment: Alignment.centerLeft,
          child: ActionChip(
            avatar: Icon(Icons.apps, size: 18, color: scheme.primary),
            label: const Text("Sophie's tools"),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => Scaffold(
                appBar: AppBar(title: const Text('Tools')),
                body: const AppListView(),
              ),
            )),
          ),
        ),
        const SizedBox(height: 12),

        // New (recent) + All + Life Area filter chips (first-class).
        SizedBox(
          height: 38,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: const Text('New'),
                  selected: _newOnly,
                  onSelected: (_) => setState(() {
                    _newOnly = true;
                    _area = null;
                  }),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text('All (${items.length})'),
                  selected: !_newOnly && _area == null,
                  onSelected: (_) => setState(() {
                    _newOnly = false;
                    _area = null;
                  }),
                ),
              ),
              for (final a in areas)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text('$a (${counts[a]})'),
                    selected: !_newOnly && _area == a,
                    onSelected: (_) => setState(() {
                      _newOnly = false;
                      _area = a;
                    }),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        if (filtered.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 40),
            child: Center(
              child: Text(
                items.isEmpty
                    ? 'Send things to Sophie and they collect here.'
                    : 'Nothing matches.',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            ),
          )
        else
          for (final item in filtered) _LibraryTile(item: item),
      ],
      ),
      const Align(
        alignment: Alignment.bottomCenter,
        child: SendToSophieButton(),
      ),
    ]);
  }
}

class _LibraryTile extends StatelessWidget {
  const _LibraryTile({required this.item});
  final LifeItem item;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final subtitle = item.summary?.trim().isNotEmpty == true
        ? item.summary!.trim()
        : (item.sourceUrl ?? '');
    return Card(
      elevation: 0,
      color: scheme.surfaceContainerHighest,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: ListTile(
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [scheme.primary, scheme.secondary]),
            shape: BoxShape.circle,
          ),
          child: Icon(_icon(item.kind), color: scheme.onPrimary, size: 20),
        ),
        title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: subtitle.isEmpty
            ? null
            : Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => openLifeItem(context, item.id),
      ),
    );
  }

  IconData _icon(LifeItemKind kind) => switch (kind) {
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

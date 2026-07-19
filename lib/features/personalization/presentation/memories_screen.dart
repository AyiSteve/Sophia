/// Purpose: "What Sophie knows about you" — a transparent, editable view of
/// everything Sophie has learned (likes, dislikes, routines, people,
/// preferences, facts), grouped by category. The user stays in control and can
/// remove anything.
/// Responsibilities: list memories grouped by category; delete on demand.
/// Dependencies: flutter_riverpod, memory providers, date formatting.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/user_memory.dart';
import 'memory_providers.dart';

/// Opens the "What Sophie knows about you" screen.
void openMemories(BuildContext context) {
  Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => const MemoriesScreen()),
  );
}

class MemoriesScreen extends ConsumerWidget {
  const MemoriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final async = ref.watch(memoriesProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('What Sophie knows about you')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const Center(child: Text('Could not load this right now.')),
        data: (memories) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            Text(
              'As you use Sophie, she learns your likes, routines and '
              'preferences so she can help you better. You\'re in control — '
              'remove anything you don\'t want kept.',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            if (memories.isEmpty)
              _empty(scheme)
            else
              for (final cat in MemoryCategory.values)
                _categorySection(context, ref, cat,
                    memories.where((m) => m.category == cat).toList(), scheme),
          ],
        ),
      ),
    );
  }

  Widget _empty(ColorScheme scheme) => Padding(
        padding: const EdgeInsets.only(top: 40),
        child: Column(
          children: [
            Icon(Icons.auto_awesome, size: 44, color: scheme.onSurfaceVariant),
            const SizedBox(height: 12),
            Text("Sophie hasn't learned anything yet",
                style: TextStyle(
                    fontWeight: FontWeight.w600, color: scheme.onSurfaceVariant)),
            const SizedBox(height: 6),
            Text('The more you chat with her, the more she tailors to you.',
                textAlign: TextAlign.center,
                style: TextStyle(color: scheme.onSurfaceVariant)),
          ],
        ),
      );

  Widget _categorySection(BuildContext context, WidgetRef ref,
      MemoryCategory cat, List<UserMemory> items, ColorScheme scheme) {
    if (items.isEmpty) return const SizedBox.shrink();
    final icon = switch (cat) {
      MemoryCategory.like => Icons.favorite,
      MemoryCategory.dislike => Icons.thumb_down_alt_outlined,
      MemoryCategory.routine => Icons.repeat,
      MemoryCategory.person => Icons.people_alt_outlined,
      MemoryCategory.preference => Icons.tune,
      MemoryCategory.fact => Icons.person_outline,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: scheme.primary),
              const SizedBox(width: 8),
              Text(cat.label,
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 15)),
            ],
          ),
          const SizedBox(height: 6),
          ...items.map((m) => _memoryTile(context, ref, m, scheme)),
        ],
      ),
    );
  }

  Widget _memoryTile(
      BuildContext context, WidgetRef ref, UserMemory m, ColorScheme scheme) {
    return Card(
      elevation: 0,
      color: scheme.surfaceContainerHighest,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ListTile(
        dense: true,
        title: Text(m.text),
        trailing: IconButton(
          icon: Icon(Icons.close, size: 18, color: scheme.onSurfaceVariant),
          tooltip: 'Forget this',
          onPressed: () => ref.read(memoryActionsProvider).delete(m.id),
        ),
      ),
    );
  }
}

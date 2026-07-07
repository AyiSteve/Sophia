/// Purpose: Archive screen — a folder of saved photos, videos, and files. Add
/// from Photos/Camera/Files, view, delete, and optionally back up to the cloud.
/// Responsibilities: render the item list; route add/view/delete/backup actions.
/// Dependencies: flutter, flutter_riverpod, archive providers, archive detail.
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/result/result.dart';
import '../domain/archive_item.dart';
import 'archive_detail_screen.dart';
import 'archive_providers.dart';

class ArchiveView extends ConsumerWidget {
  const ArchiveView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final itemsAsync = ref.watch(archiveListProvider);

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_archive',
        onPressed: () => _showAddSheet(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Add'),
      ),
      body: RefreshIndicator(
        onRefresh: () async => ref.refresh(archiveListProvider.future),
        child: itemsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => _ArchiveError(error: e),
          data: (items) => items.isEmpty
              ? ListView(
                  children: const [
                    SizedBox(height: 120),
                    Icon(Icons.folder_special_outlined,
                        size: 56, color: Colors.grey),
                    SizedBox(height: 12),
                    Center(
                        child: Text(
                            'Nothing archived yet.\nTap Add to save a photo, video, or file.',
                            textAlign: TextAlign.center)),
                  ],
                )
              : GridView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
                  gridDelegate:
                      const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                  ),
                  itemCount: items.length,
                  itemBuilder: (context, i) => _ArchiveTile(item: items[i]),
                ),
        ),
      ),
    );
  }

  void _showAddSheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Wrap(
          children: [
            for (final (icon, label, source) in const [
              (Icons.photo_library, 'Photo from library', ArchiveSource.photo),
              (Icons.video_library, 'Video from library', ArchiveSource.video),
              (Icons.photo_camera, 'Take a photo', ArchiveSource.camera),
              (Icons.insert_drive_file, 'Choose a file', ArchiveSource.file),
            ])
              ListTile(
                leading: Icon(icon),
                title: Text(label),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _add(context, ref, source);
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _add(
      BuildContext context, WidgetRef ref, ArchiveSource source) async {
    final outcome = await ref.read(archiveActionsProvider).addFrom(source);
    if (outcome == null || !context.mounted) return; // cancelled
    if (outcome case Err(:final failure)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(failure.message)),
      );
    }
  }
}

class _ArchiveTile extends ConsumerWidget {
  const _ArchiveTile({required this.item});

  final ArchiveItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => ArchiveDetailScreen(item: item)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Stack(
          fit: StackFit.expand,
          children: [
            _Thumbnail(item: item, ref: ref),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                color: Colors.black54,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                child: Text(item.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 11)),
              ),
            ),
            if (item.isBackedUp)
              const Positioned(
                top: 4,
                right: 4,
                child: Icon(Icons.cloud_done, size: 16, color: Colors.white),
              ),
          ],
        ),
      ),
    );
  }
}

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({required this.item, required this.ref});

  final ArchiveItem item;
  final WidgetRef ref;

  @override
  Widget build(BuildContext context) {
    if (item.kind == ArchiveKind.image) {
      return FutureBuilder<File>(
        future: ref.read(archiveStoreProvider).fileFor(item),
        builder: (context, snap) {
          if (snap.data == null) return _icon(Icons.image);
          return Image.file(snap.data!, fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _icon(Icons.broken_image));
        },
      );
    }
    return _icon(item.kind == ArchiveKind.video
        ? Icons.play_circle_outline
        : Icons.insert_drive_file);
  }

  Widget _icon(IconData icon) => Container(
        color: Colors.grey.shade200,
        child: Icon(icon, size: 36, color: Colors.grey.shade600),
      );
}

class _ArchiveError extends StatelessWidget {
  const _ArchiveError({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) => ListView(
        children: [
          const SizedBox(height: 100),
          const Icon(Icons.error_outline, color: Colors.red, size: 40),
          const SizedBox(height: 8),
          Center(child: Text('$error', textAlign: TextAlign.center)),
        ],
      );
}

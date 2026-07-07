/// Purpose: Detail view for one archived item — preview an image, open/share a
/// video or file, delete it, or back it up to Firebase Storage.
/// Responsibilities: render the item; route delete/backup/open actions.
/// Dependencies: flutter, flutter_riverpod, share_plus, archive providers.
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/result/result.dart';
import '../domain/archive_item.dart';
import 'archive_providers.dart';

class ArchiveDetailScreen extends ConsumerStatefulWidget {
  const ArchiveDetailScreen({super.key, required this.item});

  final ArchiveItem item;

  @override
  ConsumerState<ArchiveDetailScreen> createState() =>
      _ArchiveDetailScreenState();
}

class _ArchiveDetailScreenState extends ConsumerState<ArchiveDetailScreen> {
  bool _busy = false;

  ArchiveItem get _item => widget.item;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_item.name, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: 'Delete',
            icon: const Icon(Icons.delete_outline),
            onPressed: _busy ? null : _confirmDelete,
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(child: _preview()),
          if (_busy) const LinearProgressIndicator(minHeight: 2),
          _infoBar(),
        ],
      ),
    );
  }

  Widget _preview() {
    return FutureBuilder<File>(
      future: ref.read(archiveStoreProvider).fileFor(_item),
      builder: (context, snap) {
        final file = snap.data;
        if (file == null) {
          return const Center(child: CircularProgressIndicator());
        }
        if (_item.kind == ArchiveKind.image) {
          return InteractiveViewer(
            child: Center(
              child: Image.file(file,
                  errorBuilder: (_, __, ___) =>
                      const Text('Could not display image.')),
            ),
          );
        }
        // Video / file: no inline player — offer to open in another app.
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                  _item.kind == ArchiveKind.video
                      ? Icons.play_circle_outline
                      : Icons.insert_drive_file,
                  size: 72,
                  color: Colors.grey),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => _open(file),
                icon: const Icon(Icons.open_in_new),
                label: const Text('Open / Share'),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _infoBar() {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '${_kindLabel(_item.kind)} · ${_size(_item.sizeBytes)}'
                '${_item.isBackedUp ? ' · In Drive ☁️' : ''}',
                style: const TextStyle(color: Colors.grey),
              ),
            ),
            if (!_item.isBackedUp)
              OutlinedButton.icon(
                onPressed: _busy ? null : _backUp,
                icon: const Icon(Icons.add_to_drive_outlined, size: 18),
                label: const Text('Save to Drive'),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _open(File file) async {
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path)]));
  }

  Future<void> _backUp() async {
    setState(() => _busy = true);
    final result = await ref.read(archiveActionsProvider).backUp(_item);
    if (!mounted) return;
    setState(() => _busy = false);
    final message = switch (result) {
      Success() => 'Saved to your Google Drive (Sophie folder).',
      Err(:final failure) => 'Drive save failed: ${failure.message}',
    };
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _confirmDelete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete from archive?'),
        content: Text('"${_item.name}" will be removed from this device.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    final result = await ref.read(archiveActionsProvider).delete(_item);
    if (!mounted) return;
    if (result case Err(:final failure)) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(failure.message)));
      return;
    }
    Navigator.of(context).pop(); // back to the grid
  }

  String _kindLabel(ArchiveKind k) => switch (k) {
        ArchiveKind.image => 'Photo',
        ArchiveKind.video => 'Video',
        ArchiveKind.file => 'File',
      };

  String _size(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }
}

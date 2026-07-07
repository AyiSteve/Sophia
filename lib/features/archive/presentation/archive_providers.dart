/// Purpose: Riverpod wiring for the Archive feature.
/// Responsibilities: expose the store/cloud, the item list, and actions
/// (add from picker, delete, back up to cloud) that refresh the list.
/// Dependencies: flutter_riverpod, image_picker/file_picker, archive data.
library;

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/providers/google_providers.dart';
import '../../../core/result/result.dart';
import '../../../core/telemetry/telemetry_service.dart';
import '../data/archive_store.dart';
import '../data/drive_archive.dart';
import '../domain/archive_item.dart';

final archiveStoreProvider = Provider<ArchiveStore>(
  (ref) => ArchiveStore(ref.watch(firebaseAuthProvider)),
);

final _driveArchiveProvider = Provider<DriveArchive>(
  (ref) => DriveArchive(ref.watch(googleApiClientProvider)),
);

/// The user's archived items, newest first.
final archiveListProvider =
    FutureProvider.autoDispose<List<ArchiveItem>>((ref) async {
  final result = await ref.watch(archiveStoreProvider).list();
  return result.fold((items) => items, (failure) => throw failure);
});

/// Source the user picks from when adding.
enum ArchiveSource { photo, video, camera, file }

final archiveActionsProvider =
    Provider<ArchiveActions>((ref) => ArchiveActions(ref));

class ArchiveActions {
  ArchiveActions(this._ref);
  final Ref _ref;

  /// Picks media/a file from [source] and saves it into the archive. Returns
  /// null if the user cancelled the picker.
  Future<Result<ArchiveItem>?> addFrom(ArchiveSource source) async {
    final picked = await _pick(source);
    if (picked == null) return null;
    final result = await _ref.read(telemetryServiceProvider).track(
          'archive.add',
          () => _ref.read(archiveStoreProvider).add(picked.$1, picked.$2),
        );
    if (result.isSuccess) _ref.invalidate(archiveListProvider);
    return result;
  }

  Future<Result<void>> delete(ArchiveItem item) async {
    final result = await _ref.read(telemetryServiceProvider).track(
        'archive.delete', () => _ref.read(archiveStoreProvider).delete(item));
    if (result.isSuccess) _ref.invalidate(archiveListProvider);
    return result;
  }

  /// Backs an item up to the user's Google Drive (Sophie folder) and records
  /// its link.
  Future<Result<ArchiveItem>> backUp(ArchiveItem item) async {
    final store = _ref.read(archiveStoreProvider);
    final file = await store.fileFor(item);
    final upload = await _ref.read(telemetryServiceProvider).track(
        'archive.backup', () => _ref.read(_driveArchiveProvider).upload(item, file));
    return upload.fold(
      (url) async {
        final saved = await store.setCloudUrl(item, url);
        if (saved.isSuccess) _ref.invalidate(archiveListProvider);
        return saved;
      },
      (failure) async => Err(failure),
    );
  }

  /// Returns (file, displayName) for the chosen source, or null if cancelled.
  Future<(File, String)?> _pick(ArchiveSource source) async {
    final picker = ImagePicker();
    switch (source) {
      case ArchiveSource.photo:
        final x = await picker.pickImage(source: ImageSource.gallery);
        return x == null ? null : (File(x.path), x.name);
      case ArchiveSource.camera:
        final x = await picker.pickImage(source: ImageSource.camera);
        return x == null ? null : (File(x.path), x.name);
      case ArchiveSource.video:
        final x = await picker.pickVideo(source: ImageSource.gallery);
        return x == null ? null : (File(x.path), x.name);
      case ArchiveSource.file:
        final r = await FilePicker.pickFiles();
        final p = r?.files.single;
        return (p?.path == null) ? null : (File(p!.path!), p.name);
    }
  }
}

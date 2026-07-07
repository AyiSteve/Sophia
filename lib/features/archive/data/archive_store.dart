/// Purpose: On-device storage for the Archive. Copies saved files into a private
/// per-user directory and maintains a JSON metadata index alongside them.
/// Responsibilities: add/list/delete items; resolve an item's File; record a
/// cloud backup URL. No UI, no AI, no networking.
/// Dependencies: path_provider, firebase_auth (uid namespace), dart:io.
library;

import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/result/failure.dart';
import '../../../core/result/result.dart';
import '../domain/archive_item.dart';

class ArchiveStore {
  ArchiveStore(this._auth);

  final FirebaseAuth _auth;

  String get _uid => _auth.currentUser?.uid ?? 'anon';

  /// The per-user archive directory (created on first use).
  Future<Directory> _dir() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/archive/$_uid');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<File> _indexFile() async => File('${(await _dir()).path}/index.json');

  /// Lists items, newest first.
  Future<Result<List<ArchiveItem>>> list() async {
    try {
      final file = await _indexFile();
      if (!await file.exists()) return const Success([]);
      final raw = await file.readAsString();
      final items = (jsonDecode(raw) as List)
          .map((e) => ArchiveItem.fromJson((e as Map).cast<String, dynamic>()))
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return Success(items);
    } catch (e) {
      return Err(UnknownFailure('Could not read the archive: $e'));
    }
  }

  /// Copies [source] into the archive and records it.
  Future<Result<ArchiveItem>> add(File source, String displayName) async {
    try {
      if (!await source.exists()) {
        return const Err(NotFoundFailure('The file no longer exists.'));
      }
      final dir = await _dir();
      final stamp = DateTime.now().microsecondsSinceEpoch;
      final safe = displayName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      final storedName = '${stamp}_$safe';
      final dest = await source.copy('${dir.path}/$storedName');
      final item = ArchiveItem(
        id: 'a$stamp',
        name: displayName,
        storedName: storedName,
        kind: archiveKindFromName(displayName),
        sizeBytes: await dest.length(),
        createdAt: DateTime.now(),
      );
      final current = (await list()).valueOrNull ?? const [];
      await _writeIndex([item, ...current]);
      return Success(item);
    } catch (e) {
      return Err(UnknownFailure('Could not save to the archive: $e'));
    }
  }

  /// The on-disk File for [item] (may not exist if it was removed externally).
  Future<File> fileFor(ArchiveItem item) async =>
      File('${(await _dir()).path}/${item.storedName}');

  Future<Result<void>> delete(ArchiveItem item) async {
    try {
      final file = await fileFor(item);
      if (await file.exists()) await file.delete();
      final remaining =
          (await list()).valueOrNull?.where((i) => i.id != item.id).toList() ??
              const [];
      await _writeIndex(remaining);
      return const Success(null);
    } catch (e) {
      return Err(UnknownFailure('Could not delete the item: $e'));
    }
  }

  /// Records a cloud backup URL for [item].
  Future<Result<ArchiveItem>> setCloudUrl(ArchiveItem item, String url) async {
    try {
      final items = (await list()).valueOrNull ?? const [];
      final updated = item.copyWith(cloudUrl: url);
      await _writeIndex([
        for (final i in items) i.id == item.id ? updated : i,
      ]);
      return Success(updated);
    } catch (e) {
      return Err(UnknownFailure('Could not update the item: $e'));
    }
  }

  Future<void> _writeIndex(List<ArchiveItem> items) async {
    final file = await _indexFile();
    await file.writeAsString(jsonEncode([for (final i in items) i.toJson()]));
  }
}

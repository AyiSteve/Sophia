/// Purpose: Backs archive items up to the user's Google Drive, inside a folder
/// named "Sophie" (created once, reused thereafter).
/// Responsibilities: find-or-create the Sophie folder; upload a file into it and
/// return its Drive link. Uses the existing `drive.file` scope (no new consent).
/// Dependencies: googleapis Drive, GoogleApiClient.
library;

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:googleapis/drive/v3.dart' as drive;

import '../../../core/google/google_api_client.dart';
import '../../../core/google/google_scopes.dart';
import '../../../core/providers/google_providers.dart';
import '../../../core/result/failure.dart';
import '../../../core/result/result.dart';
import '../domain/archive_item.dart';

final driveArchiveProvider = Provider<DriveArchive>(
  (ref) => DriveArchive(ref.watch(googleApiClientProvider)),
);

/// A file stored in the user's Sophie Drive folder.
typedef DriveFileRef = ({String id, String link});

class DriveArchive {
  DriveArchive(this._apiClient);

  final GoogleApiClient _apiClient;

  static const String _folderName = 'Sophie';
  static const String _folderMime = 'application/vnd.google-apps.folder';

  /// Uploads [file] (named [name]) into the Sophie Drive folder and returns its
  /// Drive id + view link.
  Future<Result<DriveFileRef>> uploadFile(File file, String name) async {
    final clientResult =
        await _apiClient.authenticatedClient(const [GoogleScopes.driveFile]);
    switch (clientResult) {
      case Err(:final failure):
        return Err(failure);
      case Success(:final value):
        try {
          final api = drive.DriveApi(value);
          final folderId = await _sophieFolderId(api);
          final media = drive.Media(file.openRead(), await file.length());
          final created = await api.files.create(
            drive.File()
              ..name = name
              ..parents = [folderId],
            uploadMedia: media,
            $fields: 'id,webViewLink',
          );
          final link = created.webViewLink ??
              'https://drive.google.com/file/d/${created.id}/view';
          return Success((id: created.id ?? '', link: link));
        } catch (e) {
          return Err(NetworkFailure('Drive upload failed: $e'));
        }
    }
  }

  /// Backwards-compatible: uploads an archive item, returning just the link.
  Future<Result<String>> upload(ArchiveItem item, File file) async =>
      (await uploadFile(file, item.name)).fold(
        (ref) => Success(ref.link),
        (failure) => Err(failure),
      );

  /// Finds the app-created "Sophie" folder, creating it on first use.
  Future<String> _sophieFolderId(drive.DriveApi api) async {
    final existing = await api.files.list(
      q: "mimeType='$_folderMime' and name='$_folderName' and trashed=false",
      spaces: 'drive',
      $fields: 'files(id,name)',
    );
    final files = existing.files;
    if (files != null && files.isNotEmpty && files.first.id != null) {
      return files.first.id!;
    }
    final folder = await api.files.create(
      drive.File()
        ..name = _folderName
        ..mimeType = _folderMime,
      $fields: 'id',
    );
    return folder.id!;
  }
}

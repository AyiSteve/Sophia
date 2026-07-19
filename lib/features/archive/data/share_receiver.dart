/// Purpose: Receives files/photos/videos/links shared into Sophie from other
/// apps (the iOS Share Sheet). Rather than saving silently, an incoming share is
/// held in [pendingShareProvider] so the UI can ask the user to Save or Cancel.
/// On save: media/files go to the Archive; a link is read + summarized by Sophie
/// into the "Saved Links" Google Doc.
/// Responsibilities: listen for the launch-share + live share stream; stage the
/// share for confirmation; commit the user's choice.
/// Dependencies: receive_sharing_intent (needs the iOS Share Extension target),
/// archive store, shared-link processor.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

import '../../../app/app.dart';
import '../../ai/data/shared_link_processor.dart';
import '../../lifeitem/data/capture_service.dart';
import '../../lifeitem/domain/life_item.dart';
import '../../lifeitem/presentation/life_item_providers.dart';
import '../domain/archive_item.dart';
import '../presentation/archive_providers.dart';
import 'archive_store.dart';
import 'drive_archive.dart';

final shareReceiverProvider = Provider<ShareReceiver>((ref) => ShareReceiver(ref));

/// A share waiting for the user to confirm (Save / Cancel). Null when none.
final pendingShareProvider =
    StateProvider<List<SharedMediaFile>?>((ref) => null);

class ShareReceiver {
  ShareReceiver(this._ref);

  final Ref _ref;
  StreamSubscription<List<SharedMediaFile>>? _sub;

  /// Start listening. Handles both items that launched the app from the share
  /// sheet and items shared while the app is already open. Incoming items are
  /// staged for confirmation, not saved immediately.
  Future<void> start() async {
    debugPrint('[SHARE] start(): listening');
    _sub ??= ReceiveSharingIntent.instance.getMediaStream().listen((files) {
      debugPrint('[SHARE] stream fired: ${files.length} item(s)');
      _stage(files);
    }, onError: (e) => debugPrint('[SHARE] stream error: $e'));
    try {
      final initial = await ReceiveSharingIntent.instance.getInitialMedia();
      debugPrint('[SHARE] getInitialMedia: ${initial.length} item(s)');
      if (initial.isNotEmpty) {
        _stage(initial);
        ReceiveSharingIntent.instance.reset();
      }
    } catch (e) {
      debugPrint('[SHARE] getInitialMedia error: $e');
    }
  }

  void stop() {
    _sub?.cancel();
    _sub = null;
  }

  /// Puts the share in front of the user for a Save/Cancel decision.
  void _stage(List<SharedMediaFile> files) {
    if (files.isEmpty) return;
    for (final f in files) {
      debugPrint('[SHARE] staged type=${f.type.name} path=${f.path}');
    }
    _ref.read(pendingShareProvider.notifier).state = files;
  }

  /// Discards the pending share (Cancel).
  void discard() => _ref.read(pendingShareProvider.notifier).state = null;

  /// Commits the pending share (Save). Every item becomes a LifeItem (the new
  /// spine). Media/files are also copied into the Archive file store; a link is
  /// also summarized into the Saved Links doc (existing behavior preserved).
  Future<void> commit(List<SharedMediaFile> files) async {
    _ref.read(pendingShareProvider.notifier).state = null;
    final store = _ref.read(archiveStoreProvider);
    var savedAny = false;
    for (final f in files) {
      try {
        if (f.type == SharedMediaType.url || f.type == SharedMediaType.text) {
          final value = f.path.trim();
          if (value.isEmpty) continue;
          // New: capture as a LifeItem (kind inferred). Existing: summarize.
          unawaited(_ref
              .read(captureActionsProvider)
              .captureLink(value, source: CaptureSource.shareExtension));
          unawaited(_processLink(value));
          savedAny = true;
          continue;
        }
        final file = File(f.path);
        if (!await file.exists()) {
          debugPrint('[SHARE] file missing: ${f.path}');
          continue;
        }
        final name = f.path.split('/').last;
        final result = await store.add(file, name);
        final item = result.valueOrNull;
        if (item != null) {
          savedAny = true;
          debugPrint('[SHARE] saved to archive: ${item.name}');
          // New: upload to the user's Sophie Drive folder + LifeItem referencing it.
          unawaited(_captureFileToDrive(store, item, f.type));
        } else {
          debugPrint('[SHARE] save FAILED: ${result.failureOrNull?.message}');
        }
      } catch (e) {
        debugPrint('[SHARE] exception: $e');
      }
    }
    if (savedAny) {
      _ref.invalidate(archiveListProvider);
      showAppSnack('Saved to Sophie.');
    }
  }

  LifeItemKind _kindFor(SharedMediaType type) => switch (type) {
        SharedMediaType.image => LifeItemKind.image,
        SharedMediaType.video => LifeItemKind.video,
        _ => LifeItemKind.file,
      };

  /// Uploads the archived file to the user's Sophie Drive folder and creates a
  /// LifeItem referencing it (falls back to the local copy if Drive is
  /// unavailable).
  Future<void> _captureFileToDrive(
      ArchiveStore store, ArchiveItem item, SharedMediaType type) async {
    final local = await store.fileFor(item);
    final driveResult =
        await _ref.read(driveArchiveProvider).uploadFile(local, item.name);
    final driveRef = driveResult.valueOrNull;
    if (driveRef == null) {
      debugPrint('[SHARE] Drive upload failed: '
          '${driveResult.failureOrNull?.message}');
    }
    await _ref.read(captureServiceProvider).capture(RawCapture(
          source: CaptureSource.shareExtension,
          kind: _kindFor(type),
          title: item.name,
          attachments: [
            {
              'storedName': item.storedName,
              'archiveId': item.id,
              if (driveRef != null) 'driveFileId': driveRef.id,
              if (driveRef != null) 'driveLink': driveRef.link,
            }
          ],
        ));
  }

  /// Sophie reads the shared link, summarizes it, and files it in the Saved
  /// Links doc — with a toast so the user knows what's happening.
  Future<void> _processLink(String url) async {
    showAppSnack('Sophie is reading and saving that link…');
    final result = await _ref.read(sharedLinkProcessorProvider).saveAndSummarize(url);
    final title = result.valueOrNull;
    showAppSnack(title != null
        ? 'Saved to your notes: $title'
        : (result.failureOrNull?.message ?? 'Could not save that link.'));
  }
}

/// Purpose: Receives files/photos/videos shared into Sophie from other apps (the
/// iOS Share Sheet) and saves them straight into the Archive.
/// Responsibilities: listen for the launch-share + the live share stream; copy
/// each incoming file into the archive; refresh the list.
/// Dependencies: receive_sharing_intent (needs the iOS Share Extension target —
/// see SETUP_SHARE_EXTENSION.md), archive store.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

import '../presentation/archive_providers.dart';

final shareReceiverProvider = Provider<ShareReceiver>((ref) => ShareReceiver(ref));

class ShareReceiver {
  ShareReceiver(this._ref);

  final Ref _ref;
  StreamSubscription<List<SharedMediaFile>>? _sub;

  /// Start listening. Handles both files that launched the app from the share
  /// sheet and files shared while the app is already open.
  Future<void> start() async {
    _sub ??= ReceiveSharingIntent.instance
        .getMediaStream()
        .listen(_handle, onError: (_) {});
    try {
      final initial = await ReceiveSharingIntent.instance.getInitialMedia();
      if (initial.isNotEmpty) {
        await _handle(initial);
        ReceiveSharingIntent.instance.reset();
      }
    } catch (_) {/* extension not set up / nothing shared — ignore */}
  }

  void stop() {
    _sub?.cancel();
    _sub = null;
  }

  /// Copies each shared media/file into the archive (skips shared text/urls).
  Future<void> _handle(List<SharedMediaFile> files) async {
    final store = _ref.read(archiveStoreProvider);
    var savedAny = false;
    for (final f in files) {
      if (f.type == SharedMediaType.text || f.type == SharedMediaType.url) {
        continue;
      }
      final file = File(f.path);
      if (!await file.exists()) continue;
      final name = f.path.split('/').last;
      final result = await store.add(file, name);
      if (result.isSuccess) savedAny = true;
    }
    if (savedAny) _ref.invalidate(archiveListProvider);
  }
}

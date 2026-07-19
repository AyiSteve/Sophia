/// Purpose: Riverpod wiring for LifeItems — the live item stream plus capture
/// actions used by the Inbox and the Share Extension path.
/// Responsibilities: expose lifeItemsProvider + CaptureActions.
/// Dependencies: flutter_riverpod, repository + capture service.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/result/result.dart';
import '../data/capture_service.dart';
import '../data/life_item_repository.dart';
import '../domain/life_item.dart';

/// The signed-in user's LifeItems, newest first, live.
final lifeItemsProvider = StreamProvider.autoDispose<List<LifeItem>>(
  (ref) => ref.watch(lifeItemRepositoryProvider).watch(),
);

final captureActionsProvider =
    Provider<CaptureActions>((ref) => CaptureActions(ref));

class CaptureActions {
  CaptureActions(this._ref);
  final Ref _ref;

  CaptureService get _capture => _ref.read(captureServiceProvider);

  /// Capture a pasted/shared link (kind inferred lightly from the host).
  Future<Result<LifeItem>> captureLink(String url,
          {CaptureSource source = CaptureSource.inApp}) =>
      _capture.capture(RawCapture(
        source: source,
        kind: _kindForUrl(url),
        url: url.trim(),
      ));

  /// Capture a plain note.
  Future<Result<LifeItem>> captureNote(String text,
          {CaptureSource source = CaptureSource.inApp}) =>
      _capture.capture(RawCapture(
        source: source,
        kind: LifeItemKind.note,
        text: text.trim(),
      ));

  Future<Result<void>> delete(String id) =>
      _ref.read(lifeItemRepositoryProvider).delete(id);

  LifeItemKind _kindForUrl(String url) {
    final u = url.toLowerCase();
    if (u.contains('tiktok') || u.contains('douyin') ||
        u.contains('youtube') || u.contains('youtu.be') ||
        u.contains('instagram')) {
      return LifeItemKind.video;
    }
    if (u.contains('amazon') || u.contains('/dp/') || u.contains('/product')) {
      return LifeItemKind.product;
    }
    if (u.endsWith('.pdf')) return LifeItemKind.pdf;
    return LifeItemKind.link;
  }
}

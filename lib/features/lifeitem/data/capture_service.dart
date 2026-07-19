/// Purpose: The single front door for "Send it to Sophie". Any capture source
/// (Share Extension, paste, upload, camera, voice, in-app) normalizes to a
/// [RawCapture], and this service turns it into a LifeItem instantly (status:
/// captured) so the UX never blocks. Understanding/connecting/acting happen
/// asynchronously afterward (Phase 2+).
/// Responsibilities: normalize + persist a capture as a LifeItem; derive a
/// sensible title/kind.
/// Dependencies: flutter_riverpod, LifeItem repository, core Result.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/result/result.dart';
import '../domain/life_item.dart';
import 'life_item_repository.dart';

final captureServiceProvider = Provider<CaptureService>(
  (ref) => CaptureService(ref.watch(lifeItemRepositoryProvider)),
);

/// A raw, un-persisted capture from any source.
class RawCapture {
  const RawCapture({
    required this.source,
    required this.kind,
    this.url,
    this.text,
    this.title,
    this.attachments = const [],
  });

  final CaptureSource source;
  final LifeItemKind kind;
  final String? url;
  final String? text;
  final String? title;
  final List<Map<String, dynamic>> attachments;
}

class CaptureService {
  CaptureService(this._repo);

  final LifeItemRepository _repo;

  /// Persists a capture as a new LifeItem and returns it.
  Future<Result<LifeItem>> capture(RawCapture raw) {
    final now = DateTime.now();
    final item = LifeItem(
      id: 'li_${now.microsecondsSinceEpoch}',
      kind: raw.kind,
      status: LifeItemStatus.captured,
      source: raw.source,
      sourceUrl: raw.url?.trim(),
      title: _title(raw),
      rawContent: raw.text,
      attachments: raw.attachments,
      capturedAt: now,
      createdAt: now,
      updatedAt: now,
    );
    return _repo.save(item);
  }

  String _title(RawCapture raw) {
    final given = raw.title?.trim();
    if (given != null && given.isNotEmpty) return given;
    final url = raw.url?.trim();
    if (url != null && url.isNotEmpty) {
      final host = Uri.tryParse(url)?.host.replaceFirst('www.', '');
      return (host != null && host.isNotEmpty)
          ? '${kindLabel(raw.kind)} from $host'
          : url;
    }
    final text = raw.text?.trim();
    if (text != null && text.isNotEmpty) {
      return text.length > 60 ? '${text.substring(0, 60)}…' : text;
    }
    return kindLabel(raw.kind);
  }
}

/// Human label for a kind (used for titles + UI).
String kindLabel(LifeItemKind kind) => switch (kind) {
      LifeItemKind.note => 'Note',
      LifeItemKind.link => 'Link',
      LifeItemKind.video => 'Video',
      LifeItemKind.product => 'Product',
      LifeItemKind.pdf => 'PDF',
      LifeItemKind.image => 'Photo',
      LifeItemKind.screenshot => 'Screenshot',
      LifeItemKind.voice => 'Voice note',
      LifeItemKind.email => 'Email',
      LifeItemKind.event => 'Event',
      LifeItemKind.document => 'Document',
      LifeItemKind.recipe => 'Recipe',
      LifeItemKind.article => 'Article',
      LifeItemKind.place => 'Place',
      LifeItemKind.file => 'File',
    };

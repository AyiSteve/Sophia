/// Purpose: A file the user attached in chat for Sophie to act on (save to the
/// Archive, email it, etc.). Images also carry downscaled bytes so Claude can
/// see them; videos/files are referenced by path only (Claude can't read them).
/// Responsibilities: hold the attachment's location + metadata.
/// Dependencies: none (typed_data only).
library;

import 'dart:typed_data';

class PendingAttachment {
  const PendingAttachment({
    required this.path,
    required this.name,
    required this.mime,
    required this.isImage,
    this.imageBytes,
  });

  /// Absolute path of the picked file on disk.
  final String path;

  /// Display/original file name (e.g. "clip.mp4").
  final String name;

  /// MIME type (e.g. "image/jpeg", "video/mp4", "application/pdf").
  final String mime;

  /// True for images — [imageBytes] is then set for vision.
  final bool isImage;

  /// Downscaled image bytes for Claude vision (images only).
  final Uint8List? imageBytes;
}

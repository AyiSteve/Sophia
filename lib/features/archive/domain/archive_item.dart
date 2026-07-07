/// Purpose: Model for one item saved in the Archive — a photo, video, or file
/// stored on-device, optionally backed up to Firebase Storage.
/// Responsibilities: hold metadata + (de)serialize. The bytes live on disk; this
/// only records where/what.
/// Dependencies: none (pure Dart).
library;

enum ArchiveKind { image, video, file }

ArchiveKind archiveKindFromName(String name) {
  final lower = name.toLowerCase();
  const imageExt = ['.jpg', '.jpeg', '.png', '.gif', '.heic', '.webp', '.bmp'];
  const videoExt = ['.mp4', '.mov', '.m4v', '.avi', '.mkv', '.webm'];
  if (imageExt.any(lower.endsWith)) return ArchiveKind.image;
  if (videoExt.any(lower.endsWith)) return ArchiveKind.video;
  return ArchiveKind.file;
}

class ArchiveItem {
  const ArchiveItem({
    required this.id,
    required this.name,
    required this.storedName,
    required this.kind,
    required this.sizeBytes,
    required this.createdAt,
    this.cloudUrl,
  });

  /// Stable id.
  final String id;

  /// Original display name (e.g. "contract.pdf").
  final String name;

  /// The on-disk filename inside the archive directory (unique).
  final String storedName;

  final ArchiveKind kind;
  final int sizeBytes;
  final DateTime createdAt;

  /// Firebase Storage download URL once backed up; null = local only.
  final String? cloudUrl;

  bool get isBackedUp => cloudUrl != null;

  ArchiveItem copyWith({String? cloudUrl}) => ArchiveItem(
        id: id,
        name: name,
        storedName: storedName,
        kind: kind,
        sizeBytes: sizeBytes,
        createdAt: createdAt,
        cloudUrl: cloudUrl ?? this.cloudUrl,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'storedName': storedName,
        'kind': kind.name,
        'sizeBytes': sizeBytes,
        'createdAt': createdAt.toIso8601String(),
        'cloudUrl': cloudUrl,
      };

  factory ArchiveItem.fromJson(Map<String, dynamic> json) => ArchiveItem(
        id: json['id'] as String,
        name: (json['name'] ?? 'item').toString(),
        storedName: json['storedName'] as String,
        kind: ArchiveKind.values.firstWhere(
          (k) => k.name == json['kind'],
          orElse: () => ArchiveKind.file,
        ),
        sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
        createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
        cloudUrl: json['cloudUrl'] as String?,
      );
}

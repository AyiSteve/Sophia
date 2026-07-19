/// Purpose: The LifeItem — Sophie's universal object. Anything the user sends to
/// Sophie (a link, video, product, note, pdf, image, voice memo, email, event…)
/// becomes one of these, then flows through capture → understand → connect →
/// act. Existing entities (ActivePlan, Task, Document, ArchiveItem) are kept and
/// referenced by LifeItems; this is a superset spine, not a replacement.
/// Responsibilities: hold the item + all lifecycle fields; (de)serialize.
/// Dependencies: none (pure Dart). See LIFEITEM_ARCHITECTURE.md.
library;

/// What the item is. Tolerant parse — unknown values fall back to [note].
enum LifeItemKind {
  note,
  link,
  video,
  product,
  pdf,
  image,
  screenshot,
  voice,
  email,
  event,
  document,
  recipe,
  article,
  place,
  file,
}

/// Where the item is in its lifecycle.
enum LifeItemStatus { captured, enriching, enriched, needsReview, filed, archived }

/// How the item entered Sophie.
enum CaptureSource {
  shareExtension,
  paste,
  upload,
  camera,
  voice,
  emailForward,
  inApp,
  chat,
}

T _enumParse<T>(List<T> values, Object? raw, T fallback) =>
    values.firstWhere((v) => (v as Enum).name == raw, orElse: () => fallback);

class LifeItem {
  const LifeItem({
    required this.id,
    required this.kind,
    this.status = LifeItemStatus.captured,
    required this.source,
    this.sourceUrl,
    this.title = '',
    this.rawContent,
    this.summary,
    this.keyPoints = const [],
    this.tags = const [],
    this.people = const [],
    this.locations = const [],
    this.lifeAreas = const [],
    this.projectIds = const [],
    this.relatedItemIds = const [],
    this.attachments = const [],
    this.suggestedActions = const [],
    this.pinned = false,
    required this.capturedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final LifeItemKind kind;
  final LifeItemStatus status;
  final CaptureSource source;
  final String? sourceUrl;
  final String title;

  /// Original text / caption / transcript / extracted text.
  final String? rawContent;

  // — Understand (AI, filled in Phase 2) —
  final String? summary;
  final List<String> keyPoints;
  final List<String> tags;
  final List<String> people;
  final List<String> locations;

  // — Connect (Phase 3) —
  final List<String> lifeAreas;
  final List<String> projectIds; // ActivePlan ids
  final List<String> relatedItemIds;

  /// Stored files this item references (kept where they already live — the
  /// archive dir / Drive). Each map: {storedName?, driveFileId?, mime?, kind?}.
  final List<Map<String, dynamic>> attachments;

  // — Act (Phase 4) — each map: {type, label, payload, status, createdRefId}.
  final List<Map<String, dynamic>> suggestedActions;

  final bool pinned;
  final DateTime capturedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isEnriched =>
      status == LifeItemStatus.enriched || status == LifeItemStatus.filed;

  LifeItem copyWith({
    LifeItemKind? kind,
    LifeItemStatus? status,
    String? title,
    String? summary,
    List<String>? keyPoints,
    List<String>? tags,
    List<String>? people,
    List<String>? locations,
    List<String>? lifeAreas,
    List<String>? projectIds,
    List<String>? relatedItemIds,
    List<Map<String, dynamic>>? attachments,
    List<Map<String, dynamic>>? suggestedActions,
    bool? pinned,
    DateTime? updatedAt,
  }) =>
      LifeItem(
        id: id,
        kind: kind ?? this.kind,
        status: status ?? this.status,
        source: source,
        sourceUrl: sourceUrl,
        title: title ?? this.title,
        rawContent: rawContent,
        summary: summary ?? this.summary,
        keyPoints: keyPoints ?? this.keyPoints,
        tags: tags ?? this.tags,
        people: people ?? this.people,
        locations: locations ?? this.locations,
        lifeAreas: lifeAreas ?? this.lifeAreas,
        projectIds: projectIds ?? this.projectIds,
        relatedItemIds: relatedItemIds ?? this.relatedItemIds,
        attachments: attachments ?? this.attachments,
        suggestedActions: suggestedActions ?? this.suggestedActions,
        pinned: pinned ?? this.pinned,
        capturedAt: capturedAt,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.name,
        'status': status.name,
        'source': source.name,
        'sourceUrl': sourceUrl,
        'title': title,
        'rawContent': rawContent,
        'summary': summary,
        'keyPoints': keyPoints,
        'tags': tags,
        'people': people,
        'locations': locations,
        'lifeAreas': lifeAreas,
        'projectIds': projectIds,
        'relatedItemIds': relatedItemIds,
        'attachments': attachments,
        'suggestedActions': suggestedActions,
        'pinned': pinned,
        'capturedAt': capturedAt.toIso8601String(),
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory LifeItem.fromJson(Map<String, dynamic> json) {
    List<String> strs(Object? v) =>
        [for (final e in (v as List? ?? const [])) e.toString()];
    List<Map<String, dynamic>> maps(Object? v) => [
          for (final e in (v as List? ?? const []))
            (e as Map).cast<String, dynamic>()
        ];
    DateTime date(Object? v) =>
        DateTime.tryParse(v?.toString() ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0);

    return LifeItem(
      id: (json['id'] ?? '').toString(),
      kind: _enumParse(LifeItemKind.values, json['kind'], LifeItemKind.note),
      status: _enumParse(
          LifeItemStatus.values, json['status'], LifeItemStatus.captured),
      source: _enumParse(
          CaptureSource.values, json['source'], CaptureSource.inApp),
      sourceUrl: json['sourceUrl'] as String?,
      title: (json['title'] ?? '').toString(),
      rawContent: json['rawContent'] as String?,
      summary: json['summary'] as String?,
      keyPoints: strs(json['keyPoints']),
      tags: strs(json['tags']),
      people: strs(json['people']),
      locations: strs(json['locations']),
      lifeAreas: strs(json['lifeAreas']),
      projectIds: strs(json['projectIds']),
      relatedItemIds: strs(json['relatedItemIds']),
      attachments: maps(json['attachments']),
      suggestedActions: maps(json['suggestedActions']),
      pinned: json['pinned'] == true,
      capturedAt: date(json['capturedAt']),
      createdAt: date(json['createdAt']),
      updatedAt: date(json['updatedAt']),
    );
  }
}

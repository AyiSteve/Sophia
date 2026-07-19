/// Purpose: One thing Sophie has learned about the account holder — a like, a
/// dislike, a routine, an important person, a preference, or a fact. Categorized
/// so Sophie can reason about the user and the app can show a clear "what Sophie
/// knows about you" view. This is the compounding model of the user over time.
/// Responsibilities: hold the memory + category; (de)serialize.
/// Dependencies: none (pure Dart).
library;

/// The kind of thing learned — drives grouping, icons, and how Sophie uses it.
enum MemoryCategory { like, dislike, routine, person, preference, fact }

extension MemoryCategoryX on MemoryCategory {
  /// Stable key used in the model prompt and storage.
  String get key => name;

  String get label => switch (this) {
        MemoryCategory.like => 'Likes',
        MemoryCategory.dislike => 'Dislikes',
        MemoryCategory.routine => 'Routines',
        MemoryCategory.person => 'People',
        MemoryCategory.preference => 'Preferences',
        MemoryCategory.fact => 'About you',
      };

  static MemoryCategory parse(Object? raw) => MemoryCategory.values.firstWhere(
        (c) => c.name == raw,
        orElse: () => MemoryCategory.fact,
      );
}

class UserMemory {
  const UserMemory({
    required this.id,
    required this.text,
    required this.category,
    required this.createdAt,
  });

  final String id;
  final String text;
  final MemoryCategory category;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'category': category.key,
        'createdAt': createdAt.toIso8601String(),
      };

  factory UserMemory.fromJson(Map<String, dynamic> json) => UserMemory(
        id: (json['id'] ?? '').toString(),
        text: (json['text'] ?? '').toString(),
        category: MemoryCategoryX.parse(json['category']),
        createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
      );
}

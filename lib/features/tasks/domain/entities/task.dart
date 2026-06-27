/// Purpose: A to-do task — fully native (no Google dependency).
/// Responsibilities: Hold task fields + (de)serialize + copyWith.
/// Dependencies: none (pure Dart).
library;

class Task {
  const Task({
    required this.id,
    required this.title,
    this.notes,
    this.dueAt,
    this.category,
    this.done = false,
    required this.createdAt,
  });

  final String id;
  final String title;
  final String? notes;
  final DateTime? dueAt;
  final String? category;
  final bool done;
  final DateTime createdAt;

  Task copyWith({
    String? title,
    String? notes,
    DateTime? dueAt,
    String? category,
    bool? done,
  }) =>
      Task(
        id: id,
        title: title ?? this.title,
        notes: notes ?? this.notes,
        dueAt: dueAt ?? this.dueAt,
        category: category ?? this.category,
        done: done ?? this.done,
        createdAt: createdAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'notes': notes,
        'dueAt': dueAt?.toIso8601String(),
        'category': category,
        'done': done,
        'createdAt': createdAt.toIso8601String(),
      };

  factory Task.fromJson(Map<String, dynamic> json) => Task(
        id: json['id'] as String,
        title: (json['title'] ?? '').toString(),
        notes: json['notes'] as String?,
        dueAt: json['dueAt'] == null
            ? null
            : DateTime.tryParse(json['dueAt'] as String),
        category: json['category'] as String?,
        done: json['done'] == true,
        createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
      );
}

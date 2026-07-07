/// Purpose: A named chat thread ("topic") with Sophie. Each conversation keeps
/// its own message history, so the user can start a fresh chat per topic.
/// Responsibilities: hold id/title/timestamps + (de)serialize.
/// Dependencies: none (pure Dart).
library;

/// The always-present default chat. Existing (pre-topics) history migrates
/// into this one.
const String kDefaultConversationId = 'general';

/// The default topic every chat falls under unless filed elsewhere.
const String kDefaultTopic = 'General';

/// One chat thread with Sophie. Belongs to a [topic]; a topic can hold many.
class Conversation {
  const Conversation({
    required this.id,
    required this.title,
    required this.topic,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String title;

  /// The category this chat is filed under (e.g. "Work", "Trip planning").
  final String topic;
  final DateTime createdAt;
  final DateTime updatedAt;

  Conversation copyWith({String? title, String? topic, DateTime? updatedAt}) =>
      Conversation(
        id: id,
        title: title ?? this.title,
        topic: topic ?? this.topic,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'topic': topic,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory Conversation.fromJson(Map<String, dynamic> json) => Conversation(
        id: json['id'] as String,
        title: (json['title'] ?? 'Chat').toString(),
        topic: (json['topic'] ?? kDefaultTopic).toString(),
        createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
        updatedAt: DateTime.tryParse(json['updatedAt']?.toString() ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
      );
}

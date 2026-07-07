/// Purpose: Model for a single chat message in the assistant screen.
/// Responsibilities: Hold message text, author, and timestamp.
/// Dependencies: none (pure Dart).
library;

import 'dart:typed_data';

enum ChatAuthor { user, sophie }

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.text,
    required this.author,
    required this.timestamp,
    this.image,
    this.attachmentLabel,
  });

  final String id;
  final String text;
  final ChatAuthor author;
  final DateTime timestamp;

  /// Optional attached image bytes (shown in the bubble).
  final Uint8List? image;

  /// Name of a non-image attachment (video/file) shown as a chip in the bubble.
  final String? attachmentLabel;

  bool get isUser => author == ChatAuthor.user;

  /// For persistence. Image bytes are intentionally omitted (too large to store);
  /// a saved image message keeps its text + an attachment label if any.
  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'author': author.name,
        'timestamp': timestamp.toIso8601String(),
        'attachmentLabel': attachmentLabel ?? (image != null ? 'image' : null),
      };

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
        id: (json['id'] ?? '').toString(),
        text: (json['text'] ?? '').toString(),
        author: ChatAuthor.values.firstWhere(
          (a) => a.name == json['author'],
          orElse: () => ChatAuthor.sophie,
        ),
        timestamp: DateTime.tryParse(json['timestamp']?.toString() ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
        attachmentLabel: json['attachmentLabel'] as String?,
      );
}

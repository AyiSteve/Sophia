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
  });

  final String id;
  final String text;
  final ChatAuthor author;
  final DateTime timestamp;

  /// Optional attached image bytes (shown in the bubble).
  final Uint8List? image;

  bool get isUser => author == ChatAuthor.user;
}

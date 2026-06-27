/// Purpose: Serializable command objects for document mutations. The UI and the
/// AI layer both build these.
/// Responsibilities: Carry validated intent for document creation.
/// Dependencies: none (pure Dart).
library;

class CreateDocumentCommand {
  const CreateDocumentCommand({required this.title, this.content});

  final String title;

  /// Optional initial body text.
  final String? content;

  Map<String, dynamic> toJson() => {'title': title, 'content': content};
}

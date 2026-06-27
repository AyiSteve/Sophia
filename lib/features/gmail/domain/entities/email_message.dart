/// Purpose: App model for a Gmail message, decoupled from the googleapis DTO.
/// Responsibilities: Hold the fields the inbox list and detail view render.
/// Dependencies: none (pure Dart).
library;

class EmailMessage {
  const EmailMessage({
    required this.id,
    required this.from,
    required this.subject,
    required this.snippet,
    this.date,
    this.body,
  });

  final String id;
  final String from;
  final String subject;
  final String snippet;
  final DateTime? date;

  /// Full plain-text body (populated by getMessage, null in list view).
  final String? body;
}

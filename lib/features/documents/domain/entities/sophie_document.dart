/// Purpose: App model for a linked Google Doc, decoupled from the googleapis DTO.
/// Responsibilities: Hold the document fields the app lists and opens.
/// Dependencies: none (pure Dart).
library;

class SophieDocument {
  const SophieDocument({
    required this.id,
    required this.title,
    this.webViewLink,
    this.modifiedAt,
  });

  /// Google document/file id.
  final String id;
  final String title;
  final String? webViewLink;
  final DateTime? modifiedAt;

  /// A URL that opens the doc in Google Docs (web/app).
  String get openUrl =>
      webViewLink ?? 'https://docs.google.com/document/d/$id/edit';
}

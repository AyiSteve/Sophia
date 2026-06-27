/// Purpose: AI-callable documents façade. UI and the AI layer call these.
/// Responsibilities: Define the document action surface (list/search, create,
/// append). Heavy editing is delegated to Google Docs via deep-link (MVP decision).
/// Dependencies: domain entity/commands + core Result. No googleapis types here.
library;

import '../../../../core/result/result.dart';
import '../commands/document_commands.dart';
import '../entities/sophie_document.dart';

abstract interface class DocumentService {
  /// List the user's Google Docs (most recently modified first), optionally
  /// filtered by a name [query].
  ///
  /// Note: with the least-privilege `drive.file` scope this returns documents
  /// created or opened by Sophie, not the user's entire Drive.
  Future<Result<List<SophieDocument>>> listDocuments({String? query});

  /// Create a new Google Doc, optionally seeded with body text.
  Future<Result<SophieDocument>> createDocument(CreateDocumentCommand command);

  /// Append [text] to the end of an existing document's body.
  Future<Result<void>> appendText(String documentId, String text);

  /// Fetch the plain-text body of a document for in-app editing.
  Future<Result<String>> getContent(String documentId);

  /// Replace the entire body of a document with [text] (plain text). Existing
  /// rich formatting is not preserved.
  Future<Result<void>> replaceContent(String documentId, String text);

  /// Fetch the document as a Quill Delta ops JSON string (rich text), preserving
  /// bold/italic/underline/strike/link/heading/list.
  Future<Result<String>> getRichContent(String documentId);

  /// Save a Quill Delta ops JSON string back to the document, mapping the
  /// supported formatting to Google Docs styles.
  Future<Result<void>> saveRichContent(String documentId, String opsJson);
}

/// Purpose: Concrete [DocumentService] delegating to [GoogleDocsGateway].
/// Responsibilities: Apply app-level validation; keep the gateway free of policy.
/// Dependencies: GoogleDocsGateway (injected).
library;

import '../../../../core/result/failure.dart';
import '../../../../core/result/result.dart';
import '../domain/commands/document_commands.dart';
import '../domain/entities/sophie_document.dart';
import '../domain/services/document_service.dart';
import 'google_docs_gateway.dart';

class DocumentServiceImpl implements DocumentService {
  DocumentServiceImpl(this._gateway);

  final GoogleDocsGateway _gateway;

  @override
  Future<Result<List<SophieDocument>>> listDocuments({String? query}) {
    return _gateway.list(query);
  }

  @override
  Future<Result<SophieDocument>> createDocument(CreateDocumentCommand command) {
    if (command.title.trim().isEmpty) {
      return Future.value(
          const Err(ValidationFailure('Document title cannot be empty.')));
    }
    return _gateway.create(command.title.trim(), command.content);
  }

  @override
  Future<Result<void>> appendText(String documentId, String text) {
    if (documentId.isEmpty) {
      return Future.value(const Err(ValidationFailure('Missing document id.')));
    }
    if (text.isEmpty) {
      return Future.value(
          const Err(ValidationFailure('Nothing to append.')));
    }
    return _gateway.append(documentId, text);
  }

  @override
  Future<Result<String>> getContent(String documentId) {
    if (documentId.isEmpty) {
      return Future.value(const Err(ValidationFailure('Missing document id.')));
    }
    return _gateway.getContent(documentId);
  }

  @override
  Future<Result<void>> replaceContent(String documentId, String text) {
    if (documentId.isEmpty) {
      return Future.value(const Err(ValidationFailure('Missing document id.')));
    }
    return _gateway.replaceContent(documentId, text);
  }

  @override
  Future<Result<String>> getRichContent(String documentId) {
    if (documentId.isEmpty) {
      return Future.value(const Err(ValidationFailure('Missing document id.')));
    }
    return _gateway.getRichJson(documentId);
  }

  @override
  Future<Result<void>> saveRichContent(String documentId, String opsJson) {
    if (documentId.isEmpty) {
      return Future.value(const Err(ValidationFailure('Missing document id.')));
    }
    return _gateway.saveRichJson(documentId, opsJson);
  }
}

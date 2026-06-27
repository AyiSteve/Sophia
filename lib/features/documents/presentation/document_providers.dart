/// Purpose: Riverpod providers for the documents feature.
/// Responsibilities: Wire gateway + service; expose the search query, the docs
/// list (AsyncValue), and create/append actions that refresh the list.
/// Dependencies: flutter_riverpod, google_providers, documents data/domain.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/google_providers.dart';
import '../../../core/result/result.dart';
import '../../../core/telemetry/telemetry_service.dart';
import '../data/document_service_impl.dart';
import '../data/google_docs_gateway.dart';
import '../domain/commands/document_commands.dart';
import '../domain/entities/sophie_document.dart';
import '../domain/services/document_service.dart';

final _docsGatewayProvider = Provider<GoogleDocsGateway>(
  (ref) => GoogleDocsGateway(ref.watch(googleApiClientProvider)),
);

/// The documents façade implementation.
final documentServiceProvider = Provider<DocumentService>(
  (ref) => DocumentServiceImpl(ref.watch(_docsGatewayProvider)),
);

/// Current name filter for the documents list.
final documentSearchProvider = StateProvider<String>((ref) => '');

/// The documents list for the current search. Throws the [Failure] on error so
/// it surfaces as `AsyncError`.
final documentsProvider =
    FutureProvider.autoDispose<List<SophieDocument>>((ref) async {
  final query = ref.watch(documentSearchProvider).trim();
  final result = await ref
      .watch(documentServiceProvider)
      .listDocuments(query: query.isEmpty ? null : query);
  return result.fold((docs) => docs, (failure) => throw failure);
});

/// Create/append actions that refresh the list on success.
final documentActionsProvider =
    Provider<DocumentActions>((ref) => DocumentActions(ref));

class DocumentActions {
  DocumentActions(this._ref);

  final Ref _ref;

  Future<Result<SophieDocument>> create(CreateDocumentCommand command) async {
    final result = await _ref.read(telemetryServiceProvider).track(
        'document.create',
        () => _ref.read(documentServiceProvider).createDocument(command));
    if (result.isSuccess) _ref.invalidate(documentsProvider);
    return result;
  }

  Future<Result<void>> append(String documentId, String text) async {
    final result = await _ref.read(telemetryServiceProvider).track(
        'document.append',
        () => _ref.read(documentServiceProvider).appendText(documentId, text));
    if (result.isSuccess) _ref.invalidate(documentsProvider);
    return result;
  }
}

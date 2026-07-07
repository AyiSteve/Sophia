/// Purpose: Raw I/O against the Google Docs + Drive APIs ("gateway").
/// Responsibilities: Create docs, append text (Docs API), and list/search docs
/// (Drive API). Map DTOs → [SophieDocument]. No UI, no business rules.
/// Dependencies: googleapis Docs + Drive, GoogleApiClient.
library;

import 'dart:convert';

import 'package:googleapis/docs/v1.dart' as gdocs;
import 'package:googleapis/drive/v3.dart' as gdrive;

import '../../../../core/google/google_api_client.dart';
import '../../../../core/google/google_scopes.dart';
import '../../../../core/result/failure.dart';
import '../../../../core/result/result.dart';
import '../domain/entities/sophie_document.dart';

class GoogleDocsGateway {
  GoogleDocsGateway(this._apiClient);

  final GoogleApiClient _apiClient;

  static const String _docMimeType = 'application/vnd.google-apps.document';

  /// Lists Google Docs, optionally filtered by a name [query].
  Future<Result<List<SophieDocument>>> list(String? query) {
    return _withClients((docs, drive) async {
      var q = "mimeType='$_docMimeType' and trashed=false";
      final trimmed = query?.trim() ?? '';
      if (trimmed.isNotEmpty) {
        q += " and name contains '${trimmed.replaceAll("'", "\\'")}'";
      }
      final response = await drive.files.list(
        q: q,
        orderBy: 'modifiedTime desc',
        $fields: 'files(id,name,modifiedTime,webViewLink)',
        pageSize: 50,
      );
      final docsList = [
        for (final file in response.files ?? const <gdrive.File>[])
          if (file.id != null)
            SophieDocument(
              id: file.id!,
              title: file.name ?? 'Untitled',
              webViewLink: file.webViewLink,
              modifiedAt: file.modifiedTime?.toLocal(),
            ),
      ];
      return Success(docsList);
    });
  }

  /// Creates a new doc with [title] and optional initial [content].
  Future<Result<SophieDocument>> create(String title, String? content) {
    return _withClients((docs, drive) async {
      final created = await docs.documents.create(gdocs.Document(title: title));
      final id = created.documentId;
      if (id == null) {
        return const Err(UnknownFailure('Document created without an id.'));
      }
      if (content != null && content.trim().isNotEmpty) {
        await docs.documents.batchUpdate(
          gdocs.BatchUpdateDocumentRequest(requests: [
            gdocs.Request(
              insertText: gdocs.InsertTextRequest(
                text: content,
                location: gdocs.Location(index: 1),
              ),
            ),
          ]),
          id,
        );
      }
      return Success(SophieDocument(id: id, title: title));
    });
  }

  /// Returns the plain-text body of a document.
  Future<Result<String>> getContent(String documentId) {
    return _withClients((docs, drive) async {
      final doc = await docs.documents.get(documentId);
      return Success(_extractText(doc));
    });
  }

  /// Replaces the entire body with [text] (plain text). Deletes existing body
  /// content (preserving the mandatory trailing newline) then inserts the text.
  Future<Result<void>> replaceContent(String documentId, String text) {
    return _withClients((docs, drive) async {
      final doc = await docs.documents.get(documentId);

      var endIndex = 1;
      for (final element in doc.body?.content ?? const <gdocs.StructuralElement>[]) {
        if (element.endIndex != null) endIndex = element.endIndex!;
      }

      final requests = <gdocs.Request>[];
      // endIndex - 1 keeps the body's final newline (it cannot be deleted).
      if (endIndex - 1 > 1) {
        requests.add(gdocs.Request(
          deleteContentRange: gdocs.DeleteContentRangeRequest(
            range: gdocs.Range(startIndex: 1, endIndex: endIndex - 1),
          ),
        ));
      }
      if (text.isNotEmpty) {
        requests.add(gdocs.Request(
          insertText: gdocs.InsertTextRequest(
            text: text,
            location: gdocs.Location(index: 1),
          ),
        ));
      }
      if (requests.isEmpty) return const Success(null);

      await docs.documents.batchUpdate(
        gdocs.BatchUpdateDocumentRequest(requests: requests),
        documentId,
      );
      return const Success(null);
    });
  }

  // --- rich text (Quill Delta JSON) ------------------------------------------

  /// Returns the document as a Quill Delta ops JSON string (rich text).
  Future<Result<String>> getRichJson(String documentId) {
    return _withClients((docs, drive) async {
      final doc = await docs.documents.get(documentId);
      return Success(jsonEncode(_docToOps(doc)));
    });
  }

  /// Replaces the document body from a Quill Delta ops JSON string, preserving
  /// the supported formatting (bold/italic/underline/strike/link/heading/list).
  Future<Result<void>> saveRichJson(String documentId, String opsJson) {
    return _withClients((docs, drive) async {
      final decoded = jsonDecode(opsJson);
      if (decoded is! List) {
        return const Err(ValidationFailure('Malformed document content.'));
      }
      final doc = await docs.documents.get(documentId);
      var endIndex = 1;
      for (final element in doc.body?.content ?? const <gdocs.StructuralElement>[]) {
        if (element.endIndex != null) endIndex = element.endIndex!;
      }
      final requests = _opsToRequests(decoded, endIndex);
      if (requests.isEmpty) return const Success(null);
      await docs.documents.batchUpdate(
        gdocs.BatchUpdateDocumentRequest(requests: requests),
        documentId,
      );
      return const Success(null);
    });
  }

  /// Google Docs Document → Quill Delta ops. Block attributes (header/list) ride
  /// on the paragraph's newline op, inline attributes ride on text ops.
  List<Map<String, dynamic>> _docToOps(gdocs.Document doc) {
    final ops = <Map<String, dynamic>>[];
    for (final element in doc.body?.content ?? const <gdocs.StructuralElement>[]) {
      final paragraph = element.paragraph;
      if (paragraph == null) continue;
      final block = _blockAttributes(paragraph);
      for (final pe in paragraph.elements ?? const <gdocs.ParagraphElement>[]) {
        final run = pe.textRun;
        final content = run?.content;
        if (content == null || content.isEmpty) continue;
        final inline = _inlineAttributes(run!.textStyle);
        final parts = content.split('\n');
        for (var i = 0; i < parts.length; i++) {
          if (parts[i].isNotEmpty) {
            ops.add({
              'insert': parts[i],
              if (inline.isNotEmpty) 'attributes': inline,
            });
          }
          if (i < parts.length - 1) {
            ops.add({
              'insert': '\n',
              if (block.isNotEmpty) 'attributes': block,
            });
          }
        }
      }
    }
    // Quill requires the document to end with a newline.
    final lastInsert = ops.isEmpty ? null : ops.last['insert'];
    if (lastInsert is! String || !lastInsert.endsWith('\n')) {
      ops.add({'insert': '\n'});
    }
    return ops;
  }

  Map<String, dynamic> _inlineAttributes(gdocs.TextStyle? ts) {
    final attrs = <String, dynamic>{};
    if (ts?.bold == true) attrs['bold'] = true;
    if (ts?.italic == true) attrs['italic'] = true;
    if (ts?.underline == true) attrs['underline'] = true;
    if (ts?.strikethrough == true) attrs['strike'] = true;
    final url = ts?.link?.url;
    if (url != null && url.isNotEmpty) attrs['link'] = url;
    return attrs;
  }

  Map<String, dynamic> _blockAttributes(gdocs.Paragraph paragraph) {
    final attrs = <String, dynamic>{};
    final named = paragraph.paragraphStyle?.namedStyleType;
    if (named != null) {
      if (named.startsWith('HEADING_')) {
        final n = int.tryParse(named.substring('HEADING_'.length));
        if (n != null) attrs['header'] = n.clamp(1, 6);
      } else if (named == 'TITLE') {
        attrs['header'] = 1;
      } else if (named == 'SUBTITLE') {
        attrs['header'] = 2;
      }
    }
    if (paragraph.bullet != null) attrs['list'] = 'bullet';
    return attrs;
  }

  /// Quill Delta ops → Docs batchUpdate requests: replace the body text, then
  /// apply inline and paragraph styles against the new text positions.
  List<gdocs.Request> _opsToRequests(List<dynamic> ops, int existingEndIndex) {
    final buffer = StringBuffer();
    for (final op in ops) {
      if (op is Map && op['insert'] is String) buffer.write(op['insert']);
    }
    var fullText = buffer.toString();
    // The body already keeps one trailing newline; drop ours to avoid a blank line.
    final insertText =
        fullText.endsWith('\n') ? fullText.substring(0, fullText.length - 1) : fullText;

    final requests = <gdocs.Request>[];
    if (existingEndIndex - 1 > 1) {
      requests.add(gdocs.Request(
        deleteContentRange: gdocs.DeleteContentRangeRequest(
          range: gdocs.Range(startIndex: 1, endIndex: existingEndIndex - 1),
        ),
      ));
    }
    if (insertText.isNotEmpty) {
      requests.add(gdocs.Request(
        insertText: gdocs.InsertTextRequest(
          text: insertText,
          location: gdocs.Location(index: 1),
        ),
      ));
    }

    // Style pass — indices are 1-based against the inserted body.
    var index = 1;
    var paraStart = 1;
    for (final op in ops) {
      if (op is! Map) continue;
      final insert = op['insert'];
      if (insert is! String) continue;
      final attrs = op['attributes'];
      final attrMap =
          attrs is Map ? attrs.cast<String, dynamic>() : const <String, dynamic>{};
      final parts = insert.split('\n');
      for (var i = 0; i < parts.length; i++) {
        final part = parts[i];
        if (part.isNotEmpty) {
          final styleReq = _textStyleRequest(index, index + part.length, attrMap);
          if (styleReq != null) requests.add(styleReq);
          index += part.length;
        }
        if (i < parts.length - 1) {
          requests.addAll(_paragraphRequests(paraStart, index + 1, attrMap));
          index += 1;
          paraStart = index;
        }
      }
    }
    return requests;
  }

  gdocs.Request? _textStyleRequest(
      int start, int end, Map<String, dynamic> attrs) {
    final ts = gdocs.TextStyle();
    final fields = <String>[];
    if (attrs['bold'] == true) {
      ts.bold = true;
      fields.add('bold');
    }
    if (attrs['italic'] == true) {
      ts.italic = true;
      fields.add('italic');
    }
    if (attrs['underline'] == true) {
      ts.underline = true;
      fields.add('underline');
    }
    if (attrs['strike'] == true) {
      ts.strikethrough = true;
      fields.add('strikethrough');
    }
    final link = attrs['link'];
    if (link is String && link.isNotEmpty) {
      ts.link = gdocs.Link(url: link);
      fields.add('link');
    }
    if (fields.isEmpty) return null;
    return gdocs.Request(
      updateTextStyle: gdocs.UpdateTextStyleRequest(
        range: gdocs.Range(startIndex: start, endIndex: end),
        textStyle: ts,
        fields: fields.join(','),
      ),
    );
  }

  List<gdocs.Request> _paragraphRequests(
      int start, int end, Map<String, dynamic> attrs) {
    final requests = <gdocs.Request>[];
    final header = attrs['header'];
    if (header is int) {
      requests.add(gdocs.Request(
        updateParagraphStyle: gdocs.UpdateParagraphStyleRequest(
          range: gdocs.Range(startIndex: start, endIndex: end),
          paragraphStyle:
              gdocs.ParagraphStyle(namedStyleType: 'HEADING_${header.clamp(1, 6)}'),
          fields: 'namedStyleType',
        ),
      ));
    }
    final list = attrs['list'];
    if (list == 'bullet' || list == 'ordered') {
      requests.add(gdocs.Request(
        createParagraphBullets: gdocs.CreateParagraphBulletsRequest(
          range: gdocs.Range(startIndex: start, endIndex: end),
          bulletPreset: list == 'ordered'
              ? 'NUMBERED_DECIMAL_ALPHA_ROMAN'
              : 'BULLET_DISC_CIRCLE_SQUARE',
        ),
      ));
    }
    return requests;
  }

  String _extractText(gdocs.Document doc) {
    final buffer = StringBuffer();
    for (final element in doc.body?.content ?? const <gdocs.StructuralElement>[]) {
      final paragraph = element.paragraph;
      if (paragraph == null) continue;
      for (final pe in paragraph.elements ?? const <gdocs.ParagraphElement>[]) {
        final content = pe.textRun?.content;
        if (content != null) buffer.write(content);
      }
    }
    return buffer.toString();
  }

  /// Appends [text] to the end of the document body.
  Future<Result<void>> append(String documentId, String text) {
    return _withClients((docs, drive) async {
      await docs.documents.batchUpdate(
        gdocs.BatchUpdateDocumentRequest(requests: [
          gdocs.Request(
            insertText: gdocs.InsertTextRequest(
              text: text,
              endOfSegmentLocation: gdocs.EndOfSegmentLocation(),
            ),
          ),
        ]),
        documentId,
      );
      return const Success(null);
    });
  }

  Future<Result<T>> _withClients<T>(
    Future<Result<T>> Function(gdocs.DocsApi docs, gdrive.DriveApi drive) action,
  ) async {
    final clientResult = await _apiClient.authenticatedClient(const [
      GoogleScopes.documents,
      GoogleScopes.driveMetadataReadonly,
      GoogleScopes.driveFile,
    ]);
    switch (clientResult) {
      case Err(:final failure):
        return Err(failure);
      case Success(:final value):
        try {
          return await action(gdocs.DocsApi(value), gdrive.DriveApi(value));
        } catch (e) {
          return Err(NetworkFailure('Docs/Drive API error: $e'));
        }
    }
  }
}

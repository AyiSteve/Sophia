/// Purpose: In-app RICH-text editor for a Google Doc (flutter_quill). Loads the
/// doc as a Quill Delta, lets the user edit with a formatting toolbar, and saves
/// it back, preserving bold/italic/underline/strike/link/heading/list.
/// Responsibilities: Render/load/save; no API or conversion logic (the gateway
/// owns Docs↔Delta mapping behind the DocumentService façade).
/// Dependencies: flutter, flutter_riverpod, flutter_quill, url_launcher.
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../domain/entities/sophie_document.dart';
import 'document_providers.dart';

Future<void> openDocumentEditor(BuildContext context, SophieDocument document) {
  return Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => DocumentEditorScreen(document: document),
    ),
  );
}

class DocumentEditorScreen extends ConsumerStatefulWidget {
  const DocumentEditorScreen({super.key, required this.document});

  final SophieDocument document;

  @override
  ConsumerState<DocumentEditorScreen> createState() =>
      _DocumentEditorScreenState();
}

class _DocumentEditorScreenState extends ConsumerState<DocumentEditorScreen> {
  QuillController? _controller;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final result = await ref
        .read(documentServiceProvider)
        .getRichContent(widget.document.id);
    if (!mounted) return;
    result.fold(
      (json) {
        final ops = jsonDecode(json) as List<dynamic>;
        final document = ops.isEmpty
            ? Document()
            : Document.fromJson(ops);
        setState(() {
          _controller = QuillController(
            document: document,
            selection: const TextSelection.collapsed(offset: 0),
          );
          _loading = false;
        });
      },
      (failure) => setState(() {
        _loading = false;
        _error = failure.message;
      }),
    );
  }

  Future<void> _save() async {
    final controller = _controller;
    if (controller == null) return;
    setState(() => _saving = true);

    final opsJson = jsonEncode(controller.document.toDelta().toJson());
    final result = await ref
        .read(documentServiceProvider)
        .saveRichContent(widget.document.id, opsJson);
    if (!mounted) return;
    setState(() => _saving = false);
    result.fold(
      (_) {
        ref.invalidate(documentsProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Saved to Google Docs.')),
        );
      },
      (failure) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(failure.message)),
      ),
    );
  }

  Future<void> _openInGoogleDocs() async {
    await launchUrl(Uri.parse(widget.document.openUrl),
        mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.document.title, overflow: TextOverflow.ellipsis),
        actions: [
          if (_saving)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else
            IconButton(
              tooltip: 'Save',
              icon: const Icon(Icons.save_outlined),
              onPressed: (_loading || _controller == null) ? null : _save,
            ),
          PopupMenuButton<String>(
            onSelected: (_) => _openInGoogleDocs(),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'open', child: Text('Open in Google Docs')),
            ],
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 40),
              const SizedBox(height: 8),
              Text(_error!, textAlign: TextAlign.center),
            ],
          ),
        ),
      );
    }

    final controller = _controller!;
    return Column(
      children: [
        QuillSimpleToolbar(
          configurations:
              QuillSimpleToolbarConfigurations(controller: controller),
        ),
        const Divider(height: 1),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: QuillEditor.basic(
              configurations: QuillEditorConfigurations(controller: controller),
            ),
          ),
        ),
      ],
    );
  }
}

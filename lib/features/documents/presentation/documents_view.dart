/// Purpose: Documents screen — search, list, create, and open Google Docs.
/// Heavy editing opens Google Docs externally (MVP deep-link decision).
/// Responsibilities: Render the search field + docs list; create via a dialog.
/// No API logic here (delegates to providers).
/// Dependencies: flutter, flutter_riverpod, url_launcher, document providers.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/datetime/date_formatting.dart';
import '../../../core/result/failure.dart';
import '../domain/commands/document_commands.dart';
import '../domain/entities/sophie_document.dart';
import 'document_editor_screen.dart';
import 'document_providers.dart';

class DocumentsView extends ConsumerWidget {
  const DocumentsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final docsAsync = ref.watch(documentsProvider);

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_documents',
        onPressed: () => _createDocument(context, ref),
        icon: const Icon(Icons.note_add),
        label: const Text('New doc'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Search documents',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (value) =>
                  ref.read(documentSearchProvider.notifier).state = value,
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async => ref.refresh(documentsProvider.future),
              child: docsAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => _DocumentsError(error: error),
                data: (docs) => docs.isEmpty
                    ? ListView(
                        children: const [
                          SizedBox(height: 100),
                          Center(child: Text('No documents yet.')),
                        ],
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.only(bottom: 88),
                        itemCount: docs.length,
                        itemBuilder: (context, index) => _DocumentTile(
                          document: docs[index],
                          onOpen: () => _open(context, docs[index]),
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _open(BuildContext context, SophieDocument doc) =>
      openDocumentEditor(context, doc);

  Future<void> _createDocument(BuildContext context, WidgetRef ref) async {
    final command = await showDialog<CreateDocumentCommand>(
      context: context,
      builder: (_) => const _NewDocumentDialog(),
    );
    if (command == null) return;

    final result = await ref.read(documentActionsProvider).create(command);
    if (!context.mounted) return;
    result.fold(
      (doc) => _open(context, doc),
      (failure) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(failure.message)),
      ),
    );
  }
}

class _DocumentTile extends StatelessWidget {
  const _DocumentTile({required this.document, required this.onOpen});

  final SophieDocument document;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: const Icon(Icons.description, color: Colors.blue),
      title: Text(document.title),
      subtitle: document.modifiedAt == null
          ? null
          : Text('Modified ${document.modifiedAt!.ymd}'),
      trailing: const Icon(Icons.open_in_new),
      onTap: onOpen,
    );
  }
}

class _DocumentsError extends StatelessWidget {
  const _DocumentsError({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    final message =
        error is Failure ? (error as Failure).message : error.toString();
    return ListView(
      children: [
        const SizedBox(height: 80),
        const Icon(Icons.error_outline, size: 40),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Text(message, textAlign: TextAlign.center),
        ),
      ],
    );
  }
}

/// Owns its controllers; disposes them with the dialog.
class _NewDocumentDialog extends StatefulWidget {
  const _NewDocumentDialog();

  @override
  State<_NewDocumentDialog> createState() => _NewDocumentDialogState();
}

class _NewDocumentDialogState extends State<_NewDocumentDialog> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _contentController = TextEditingController();

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  void _submit() {
    final title = _titleController.text.trim();
    if (title.isEmpty) return;
    Navigator.of(context).pop(CreateDocumentCommand(
      title: title,
      content: _contentController.text.trim().isEmpty
          ? null
          : _contentController.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('New document'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _titleController,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Title',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _contentController,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Content (optional)',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Create')),
      ],
    );
  }
}

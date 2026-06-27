/// Purpose: Read a single email (loads its body via the Gmail API).
/// Responsibilities: Render the message; no API logic beyond the load.
/// Dependencies: flutter, flutter_riverpod, gmail providers.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/result/failure.dart';
import '../domain/entities/email_message.dart';
import 'gmail_providers.dart';

class EmailDetailScreen extends ConsumerStatefulWidget {
  const EmailDetailScreen({super.key, required this.summary});

  final EmailMessage summary;

  @override
  ConsumerState<EmailDetailScreen> createState() => _EmailDetailScreenState();
}

class _EmailDetailScreenState extends ConsumerState<EmailDetailScreen> {
  EmailMessage? _message;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final result =
        await ref.read(gmailServiceProvider).getMessage(widget.summary.id);
    if (!mounted) return;
    result.fold(
      (message) => setState(() {
        _message = message;
        _loading = false;
      }),
      (failure) => setState(() {
        _error = failure.message;
        _loading = false;
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final m = _message ?? widget.summary;
    return Scaffold(
      appBar: AppBar(title: Text(m.subject, overflow: TextOverflow.ellipsis)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(m.subject, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(m.from, style: Theme.of(context).textTheme.bodySmall),
          const Divider(height: 24),
          if (_loading)
            const Center(child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(),
            ))
          else if (_error != null)
            Text(_error!, style: const TextStyle(color: Colors.red))
          else
            SelectableText(
              (m.body == null || m.body!.trim().isEmpty) ? m.snippet : m.body!,
            ),
        ],
      ),
    );
  }
}

/// Renders an inline error (used by the inbox list).
class GmailError extends StatelessWidget {
  const GmailError({super.key, required this.error});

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

/// Purpose: In-app beta bug report / feedback. Collects the tester's description
/// plus a REDACTED diagnostics bundle and lets them send it (share sheet).
/// Responsibilities: gather diagnostics, share, record the submission.
/// SECURITY: attaches only metadata diagnostics — never user content.
/// Dependencies: flutter, flutter_riverpod, share_plus, diagnostics + telemetry.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/logging/crash_reporter.dart';
import '../../../core/telemetry/telemetry_service.dart';
import '../data/diagnostics_service.dart';

Future<void> openFeedback(BuildContext context) {
  return Navigator.of(context).push(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => const FeedbackScreen(),
    ),
  );
}

class FeedbackScreen extends ConsumerStatefulWidget {
  const FeedbackScreen({super.key});

  @override
  ConsumerState<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends ConsumerState<FeedbackScreen> {
  final _controller = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final description = _controller.text.trim();
    if (description.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please describe the issue.')),
      );
      return;
    }
    setState(() => _sending = true);
    final diagnostics = await ref.read(diagnosticsServiceProvider).build();
    final report = 'What happened:\n$description\n\n'
        '----- Diagnostics -----\n$diagnostics';

    CrashReporter.log('beta feedback submitted');
    ref.read(telemetryServiceProvider).recordOk('feedback.submit');

    try {
      await SharePlus.instance.share(
        ShareParams(text: report, subject: 'Sophie beta feedback'),
      );
    } catch (_) {/* user cancelled / share unavailable */}

    if (!mounted) return;
    setState(() => _sending = false);
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Thanks for the feedback!')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Report a bug'),
        actions: [
          if (_sending)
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
              icon: const Icon(Icons.send),
              tooltip: 'Send',
              onPressed: _submit,
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Tell us what went wrong, and what you expected.'),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            maxLines: 8,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              hintText: 'Describe the issue…',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            child: const Padding(
              padding: EdgeInsets.all(12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.privacy_tip_outlined, size: 18),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'We attach app diagnostics (version, platform, recent '
                      'operation history, connection status). We never include '
                      'your email contents, document text, calendar details, '
                      'sign-in tokens, or AI conversations.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

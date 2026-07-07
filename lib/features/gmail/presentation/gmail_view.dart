/// Purpose: Gmail screen — Inbox and Sent tabs + compose. Tap a message to read.
/// Responsibilities: Render each mailbox AsyncValue; navigate to read/compose.
/// No API logic (delegates to providers).
/// Dependencies: flutter, flutter_riverpod, gmail providers + screens.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/entities/email_message.dart';
import 'compose_email_screen.dart';
import 'email_detail_screen.dart';
import 'gmail_providers.dart';

class GmailView extends StatelessWidget {
  const GmailView({super.key});

  @override
  Widget build(BuildContext context) {
    // Two mailboxes: Inbox (received) and Sent (composed by the user).
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: const TabBar(
          tabs: [
            Tab(icon: Icon(Icons.inbox), text: 'Inbox'),
            Tab(icon: Icon(Icons.send), text: 'Sent'),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          heroTag: 'fab_gmail',
          onPressed: () => openComposeEmail(context),
          icon: const Icon(Icons.edit),
          label: const Text('Compose'),
        ),
        body: TabBarView(
          children: [
            _MailboxList(
              provider: inboxProvider,
              showRecipient: false,
              emptyText: 'Inbox is empty.',
            ),
            _MailboxList(
              provider: sentProvider,
              showRecipient: true,
              emptyText: 'No sent messages.',
            ),
          ],
        ),
      ),
    );
  }
}

/// Renders one mailbox from [provider]. Reused by both tabs; [showRecipient]
/// labels rows with "To" (Sent) instead of "From" (Inbox).
class _MailboxList extends ConsumerWidget {
  const _MailboxList({
    required this.provider,
    required this.showRecipient,
    required this.emptyText,
  });

  final AutoDisposeFutureProvider<List<EmailMessage>> provider;
  final bool showRecipient;
  final String emptyText;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final messagesAsync = ref.watch(provider);

    return RefreshIndicator(
      onRefresh: () async => ref.refresh(provider.future),
      child: messagesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => GmailError(error: error),
        data: (messages) => messages.isEmpty
            ? ListView(
                children: [
                  const SizedBox(height: 100),
                  Center(child: Text(emptyText)),
                ],
              )
            : ListView.separated(
                itemCount: messages.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, index) => _EmailTile(
                  message: messages[index],
                  showRecipient: showRecipient,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) =>
                          EmailDetailScreen(summary: messages[index]),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

class _EmailTile extends StatelessWidget {
  const _EmailTile({
    required this.message,
    required this.showRecipient,
    required this.onTap,
  });

  final EmailMessage message;
  final bool showRecipient;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Sent rows lead with who it went TO; inbox rows with who it's FROM.
    final headline = showRecipient
        ? 'To: ${_contact(message.to)}'
        : _contact(message.from);

    return ListTile(
      leading: CircleAvatar(
        child: Icon(showRecipient ? Icons.send_outlined : Icons.email_outlined),
      ),
      title: Text(headline, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(message.subject,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w500)),
          Text(message.snippet, maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
      isThreeLine: true,
      onTap: onTap,
    );
  }

  /// "Alex Lee <alex@x.com>" → "Alex Lee"; bare address stays as-is. Empty → "—".
  String _contact(String value) {
    if (value.trim().isEmpty) return '—';
    final match = RegExp(r'^(.*?)\s*<').firstMatch(value);
    final name = match?.group(1)?.trim();
    return (name == null || name.isEmpty) ? value : name;
  }
}

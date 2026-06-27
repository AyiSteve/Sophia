/// Purpose: Gmail screen — inbox list + compose. Tap a message to read it.
/// Responsibilities: Render the inbox AsyncValue; navigate to read/compose.
/// No API logic (delegates to providers).
/// Dependencies: flutter, flutter_riverpod, gmail providers + screens.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/entities/email_message.dart';
import 'compose_email_screen.dart';
import 'email_detail_screen.dart';
import 'gmail_providers.dart';

class GmailView extends ConsumerWidget {
  const GmailView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inboxAsync = ref.watch(inboxProvider);

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_gmail',
        onPressed: () => openComposeEmail(context),
        icon: const Icon(Icons.edit),
        label: const Text('Compose'),
      ),
      body: RefreshIndicator(
        onRefresh: () async => ref.refresh(inboxProvider.future),
        child: inboxAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => GmailError(error: error),
          data: (messages) => messages.isEmpty
              ? ListView(
                  children: const [
                    SizedBox(height: 100),
                    Center(child: Text('Inbox is empty.')),
                  ],
                )
              : ListView.separated(
                  itemCount: messages.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) => _EmailTile(
                    message: messages[index],
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) =>
                            EmailDetailScreen(summary: messages[index]),
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

class _EmailTile extends StatelessWidget {
  const _EmailTile({required this.message, required this.onTap});

  final EmailMessage message;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: const CircleAvatar(child: Icon(Icons.email_outlined)),
      title: Text(_sender(message.from),
          maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(message.subject,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w500)),
          Text(message.snippet,
              maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
      isThreeLine: true,
      onTap: onTap,
    );
  }

  /// "Alex Lee <alex@x.com>" → "Alex Lee"; bare address stays as-is.
  String _sender(String from) {
    final match = RegExp(r'^(.*?)\s*<').firstMatch(from);
    final name = match?.group(1)?.trim();
    return (name == null || name.isEmpty) ? from : name;
  }
}

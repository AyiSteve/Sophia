/// Purpose: The floating "Type to start" button — the primary entry into a new
/// chat. Prompts for a chat name, creates it under the current topic, and opens
/// it. Shared by the Home dashboard and the Chat page.
/// Responsibilities: name → create → open a fresh chat.
/// Dependencies: flutter_riverpod, conversation providers, name dialog, openChat.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'conversation_providers.dart';
import 'name_dialog.dart';
import 'open_chat.dart';

/// A floating pill button (no surrounding bar) that starts a new chat in the
/// currently selected topic.
class StartChatButton extends ConsumerWidget {
  const StartChatButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: SizedBox(
          height: 56,
          child: FilledButton.icon(
            onPressed: () => _startNewChat(context, ref),
            icon: const Icon(Icons.chat_bubble_outline),
            label: const Text('Type to start',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            style: FilledButton.styleFrom(
              elevation: 6,
              shape:
                  RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _startNewChat(BuildContext context, WidgetRef ref) async {
    // Ask the user to name the new chat, then create + open it.
    final name = await showDialog<String>(
      context: context,
      builder: (_) => const NameDialog(
        title: 'Name this chat',
        label: 'Chat name',
        hint: 'e.g. Budget questions',
        action: 'Start',
      ),
    );
    if (name == null) return; // cancelled
    final topic = ref.read(currentTopicProvider);
    final conv = await ref.read(conversationsProvider.notifier).create(
          topic: topic,
          title: name.trim().isEmpty ? null : name.trim(),
        );
    ref.read(currentConversationIdProvider.notifier).state = conv.id;
    if (context.mounted) openChat(context, ref);
  }
}

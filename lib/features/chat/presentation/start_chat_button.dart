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
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(28),
            onTap: () => _startNewChat(context, ref),
            child: Ink(
              height: 56,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [scheme.primary, scheme.secondary],
                ),
                borderRadius: BorderRadius.circular(28),
                boxShadow: [
                  BoxShadow(
                    color: scheme.primary.withOpacity(0.45),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.auto_awesome, color: scheme.onPrimary, size: 20),
                    const SizedBox(width: 10),
                    Text('Type to start',
                        style: TextStyle(
                            color: scheme.onPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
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

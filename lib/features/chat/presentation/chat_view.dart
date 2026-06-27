/// Purpose: The assistant (home) screen — chat with Sophie to manage the
/// calendar and documents. Claude is provided through Sophie's backend, so no
/// per-user setup is needed.
/// Responsibilities: Render messages + input + a typing indicator. No AI logic.
/// Dependencies: flutter, flutter_riverpod, chat + assistant providers.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../ai/data/assistant_orchestrator.dart';
import 'chat_controller.dart';
import 'widgets/chat_bubble.dart';
import 'widgets/chat_input_bar.dart';

class ChatView extends ConsumerWidget {
  const ChatView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final messages = ref.watch(chatControllerProvider);
    final sending = ref.watch(assistantSendingProvider);

    // Approval gate: when Sophie wants to perform a mutating action, ask first.
    ref.listen(assistantConfirmationProvider, (_, next) {
      if (next != null && !next.decision.isCompleted) {
        _askApproval(context, next);
      }
    });

    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            reverse: true,
            padding: const EdgeInsets.symmetric(vertical: 12),
            itemCount: messages.length,
            itemBuilder: (context, index) {
              final message = messages[messages.length - 1 - index];
              return ChatBubble(message: message);
            },
          ),
        ),
        if (sending) const _TypingIndicator(),
        const Divider(height: 1),
        ChatInputBar(
          onSend: (text, image, mediaType) => ref
              .read(chatControllerProvider.notifier)
              .send(text, image: image, imageMediaType: mediaType),
        ),
      ],
    );
  }
}

Future<void> _askApproval(
    BuildContext context, AssistantConfirmation confirmation) async {
  final approved = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => AlertDialog(
      title: const Text('Approve this action?'),
      content: Text(confirmation.summary),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Decline'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Approve'),
        ),
      ],
    ),
  );
  if (!confirmation.decision.isCompleted) {
    confirmation.decision.complete(approved ?? false);
  }
}

class _TypingIndicator extends StatelessWidget {
  const _TypingIndicator();

  @override
  Widget build(BuildContext context) {
    return const Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 4, 0, 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 8),
            Text('Sophie is working…'),
          ],
        ),
      ),
    );
  }
}

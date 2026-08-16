/// Purpose: The assistant (home) screen — chat with Sophie to manage the
/// calendar and documents. Claude is provided through Sophie's backend, so no
/// per-user setup is needed.
/// Responsibilities: Render messages + input + a typing indicator. No AI logic.
/// Dependencies: flutter, flutter_riverpod, chat + assistant providers.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/datetime/date_formatting.dart';
import '../../ai/data/assistant_orchestrator.dart';
import '../domain/entities/chat_message.dart';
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
          // Tap anywhere on the conversation to dismiss the keyboard (it has no
          // "return" key of its own since the input is multi-line).
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => FocusScope.of(context).unfocus(),
            child: ListView.builder(
              reverse: true,
              // Dragging the messages also lowers the keyboard.
              keyboardDismissBehavior:
                  ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.symmetric(vertical: 12),
              itemCount: messages.length,
              itemBuilder: (context, index) {
                final i = messages.length - 1 - index; // chronological index
                final message = messages[i];
                final previous = i > 0 ? messages[i - 1] : null;
                return Column(
                  children: [
                    if (_showTimeBefore(message, previous))
                      _TimeSeparator(message.timestamp),
                    ChatBubble(message: message),
                  ],
                );
              },
            ),
          ),
        ),
        if (sending) const _TypingIndicator(),
        const Divider(height: 1),
        ChatInputBar(
          onSend: (text, attachment) => ref
              .read(chatControllerProvider.notifier)
              .send(text, attachment: attachment),
        ),
      ],
    );
  }
}

/// Whether to show a time label above [message]: on the first message, or when
/// 5+ minutes have passed since the previous one (WeChat/Instagram style).
/// Legacy messages with no real timestamp (pre-timestamp builds) are skipped.
bool _showTimeBefore(ChatMessage message, ChatMessage? previous) {
  if (message.timestamp.isBefore(DateTime(2000))) return false;
  if (previous == null) return true;
  return message.timestamp.difference(previous.timestamp).inMinutes.abs() >= 5;
}

/// Centered, muted time label between message groups.
class _TimeSeparator extends StatelessWidget {
  const _TimeSeparator(this.time);

  final DateTime time;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final sameDay =
        time.year == now.year && time.month == now.month && time.day == now.day;
    final label = sameDay ? time.hm : '${time.mediumDate} · ${time.hm}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
      ),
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

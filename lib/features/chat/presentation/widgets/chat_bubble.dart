/// Purpose: Renders a single chat message as a styled bubble — Sophie's replies
/// get an avatar + soft surface bubble with rich formatting; the user's get a
/// gradient bubble. Presentation only.
/// Dependencies: flutter, chat entity, styled message renderer.
library;

import 'package:flutter/material.dart';

import '../../domain/entities/chat_message.dart';
import 'styled_message.dart';

class ChatBubble extends StatelessWidget {
  const ChatBubble({super.key, required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isUser = message.isUser;
    final onBubble = isUser ? scheme.onPrimary : scheme.onSurface;

    final bubble = Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
      constraints: BoxConstraints(maxWidth: isUser ? 280 : 300),
      decoration: BoxDecoration(
        gradient: isUser
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [scheme.primary, scheme.secondary])
            : null,
        color: isUser ? null : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(18),
          topRight: const Radius.circular(18),
          bottomLeft: Radius.circular(isUser ? 18 : 5),
          bottomRight: Radius.circular(isUser ? 5 : 18),
        ),
        boxShadow: [
          BoxShadow(
            color: (isUser ? scheme.primary : Colors.black).withOpacity(0.12),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment:
            isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (message.image != null)
            Padding(
              padding: EdgeInsets.only(bottom: message.text.isEmpty ? 0 : 8),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child:
                    Image.memory(message.image!, width: 220, fit: BoxFit.cover),
              ),
            ),
          if (message.attachmentLabel != null)
            Padding(
              padding: EdgeInsets.only(bottom: message.text.isEmpty ? 0 : 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.attach_file, size: 16, color: onBubble),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      message.attachmentLabel!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontStyle: FontStyle.italic, color: onBubble),
                    ),
                  ),
                ],
              ),
            ),
          if (message.text.isNotEmpty)
            // Sophie's replies render styled (bold, lists, headings, callouts);
            // the user's own text stays plain.
            isUser
                ? Text(message.text, style: TextStyle(color: onBubble))
                : StyledMessage(text: message.text, color: onBubble),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 12),
      child: Align(
        alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
        child: isUser
            ? bubble
            : Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SophieAvatar(scheme: scheme),
                  const SizedBox(width: 8),
                  Flexible(child: bubble),
                ],
              ),
      ),
    );
  }
}

class _SophieAvatar extends StatelessWidget {
  const _SophieAvatar({required this.scheme});
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) => Container(
        width: 30,
        height: 30,
        margin: const EdgeInsets.only(top: 2),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [scheme.primary, scheme.secondary],
          ),
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: scheme.primary.withOpacity(0.35),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Icon(Icons.auto_awesome, size: 16, color: scheme.onPrimary),
      );
}

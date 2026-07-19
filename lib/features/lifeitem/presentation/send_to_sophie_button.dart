/// Purpose: The floating "Send to Sophie" capture button — paste a link or jot a
/// note and it becomes a LifeItem (then enriches). Shared by the Library.
/// Responsibilities: prompt for text; route to captureLink/captureNote.
/// Dependencies: flutter_riverpod, capture actions.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'life_item_providers.dart';

class SendToSophieButton extends ConsumerWidget {
  const SendToSophieButton({super.key});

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
            onTap: () => _capture(context, ref),
            child: Ink(
              height: 56,
              decoration: BoxDecoration(
                gradient:
                    LinearGradient(colors: [scheme.primary, scheme.secondary]),
                borderRadius: BorderRadius.circular(28),
                boxShadow: [
                  BoxShadow(
                      color: scheme.primary.withOpacity(0.45),
                      blurRadius: 18,
                      offset: const Offset(0, 6)),
                ],
              ),
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add, color: scheme.onPrimary, size: 22),
                    const SizedBox(width: 8),
                    Text('Send to Sophie',
                        style: TextStyle(
                            color: scheme.onPrimary,
                            fontSize: 17,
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

  Future<void> _capture(BuildContext context, WidgetRef ref) async {
    final controller = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Send to Sophie'),
        content: TextField(
          controller: controller,
          autofocus: true,
          minLines: 1,
          maxLines: 4,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            hintText: 'Paste a link or jot a note…',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, controller.text),
              child: const Text('Save')),
        ],
      ),
    );
    final text = value?.trim();
    if (text == null || text.isEmpty) return;
    final looksLikeUrl = RegExp(r'^https?://').hasMatch(text);
    final actions = ref.read(captureActionsProvider);
    if (looksLikeUrl) {
      await actions.captureLink(text);
    } else {
      await actions.captureNote(text);
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Saved to Sophie.')));
    }
  }
}

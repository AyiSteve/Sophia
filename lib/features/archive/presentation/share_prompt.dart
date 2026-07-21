/// Purpose: The "Save to Sophie?" screen shown whenever something is shared into
/// Sophie. Driven by a `watch` of [pendingShareProvider] (not a one-shot
/// listener), so it reliably appears no matter when the share arrives — even on
/// a cold start where the app is launched by the share sheet before the shell
/// finishes building.
/// Responsibilities: preview the incoming share; Save → commit, Cancel →
/// discard.
/// Dependencies: flutter, flutter_riverpod, receive_sharing_intent, share
/// receiver.
library;

import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

import '../data/share_receiver.dart';

/// Full-screen overlay asking the user to Save or Cancel a pending share.
/// Renders nothing when no share is waiting.
class SharePrompt extends ConsumerWidget {
  const SharePrompt({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending = ref.watch(pendingShareProvider);
    if (pending == null || pending.isEmpty) return const SizedBox.shrink();

    final scheme = Theme.of(context).colorScheme;
    final receiver = ref.read(shareReceiverProvider);
    final isLink = pending.every((f) =>
        f.type == SharedMediaType.url || f.type == SharedMediaType.text);

    return Positioned.fill(
      child: Stack(
        children: [
          // Dimmed, blurred scrim over the app.
          Positioned.fill(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
              child: Container(color: Colors.black.withOpacity(0.45)),
            ),
          ),
          Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Material(
                  color: scheme.surface,
                  borderRadius: BorderRadius.circular(26),
                  elevation: 16,
                  child: Padding(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 46,
                              height: 46,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(
                                    colors: [scheme.primary, scheme.secondary]),
                              ),
                              child: const Icon(Icons.auto_awesome,
                                  color: Colors.white, size: 24),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Text(
                                'Save to Sophie?',
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  color: scheme.onSurface,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        _Preview(files: pending),
                        const SizedBox(height: 14),
                        Text(
                          isLink
                              ? 'Sophie will read this and file it in your Library, '
                                  'connecting it to your plans.'
                              : 'Sophie will save this to your Library and back it '
                                  'up to your Sophie folder.',
                          style: TextStyle(
                            fontSize: 13.5,
                            height: 1.35,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 22),
                        Row(
                          children: [
                            Expanded(
                              child: TextButton(
                                onPressed: () => receiver.discard(),
                                style: TextButton.styleFrom(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 14),
                                ),
                                child: const Text('Cancel'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              flex: 2,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
                                  gradient: LinearGradient(
                                      colors: [scheme.primary, scheme.secondary]),
                                  boxShadow: [
                                    BoxShadow(
                                      color: scheme.primary.withOpacity(0.35),
                                      blurRadius: 12,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: TextButton(
                                  onPressed: () => receiver.commit(pending),
                                  style: TextButton.styleFrom(
                                    foregroundColor: Colors.white,
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 14),
                                  ),
                                  child: const Text(
                                    'Save to Sophie',
                                    style: TextStyle(fontWeight: FontWeight.w700),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A compact preview of what's being shared: a thumbnail for a single image,
/// otherwise an icon + label describing the batch.
class _Preview extends StatelessWidget {
  const _Preview({required this.files});

  final List<SharedMediaFile> files;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final single = files.length == 1 ? files.first : null;

    Widget leading;
    if (single != null && single.type == SharedMediaType.image) {
      leading = ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.file(
          File(single.path),
          width: 56,
          height: 56,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _iconBox(scheme, Icons.image),
        ),
      );
    } else {
      leading = _iconBox(scheme, _iconFor(files));
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withOpacity(0.5),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          leading,
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _label(files),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _iconBox(ColorScheme scheme, IconData icon) => Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: LinearGradient(colors: [
            scheme.primary.withOpacity(0.18),
            scheme.secondary.withOpacity(0.18),
          ]),
        ),
        child: Icon(icon, color: scheme.primary, size: 26),
      );

  IconData _iconFor(List<SharedMediaFile> files) {
    if (files.every((f) =>
        f.type == SharedMediaType.url || f.type == SharedMediaType.text)) {
      return Icons.link;
    }
    if (files.length == 1) {
      return switch (files.first.type) {
        SharedMediaType.image => Icons.image,
        SharedMediaType.video => Icons.play_circle,
        _ => Icons.insert_drive_file,
      };
    }
    return Icons.collections;
  }

  String _label(List<SharedMediaFile> files) {
    if (files.length == 1) {
      final f = files.first;
      if (f.type == SharedMediaType.url || f.type == SharedMediaType.text) {
        final host = Uri.tryParse(f.path.trim())?.host.replaceFirst('www.', '');
        return (host != null && host.isNotEmpty) ? f.path.trim() : f.path.trim();
      }
      return f.path.split('/').last;
    }
    return '${files.length} items';
  }
}

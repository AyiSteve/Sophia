/// Purpose: A consistent icon-on-the-left row used throughout the event editor.
/// Responsibilities: Layout only — a leading icon and a flexible content slot,
/// optionally tappable.
/// Dependencies: flutter.
library;

import 'package:flutter/material.dart';

class EditorRow extends StatelessWidget {
  const EditorRow({
    super.key,
    required this.icon,
    required this.child,
    this.onTap,
  });

  final IconData icon;
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: Theme.of(context).colorScheme.outline),
          const SizedBox(width: 16),
          Expanded(child: child),
        ],
      ),
    );

    if (onTap == null) return content;
    return InkWell(onTap: onTap, child: content);
  }
}

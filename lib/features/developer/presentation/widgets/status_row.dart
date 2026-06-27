/// Purpose: A label/value row for the developer screen, with an optional status
/// dot (ok/warn/bad).
/// Dependencies: flutter.
library;

import 'package:flutter/material.dart';

enum RowStatus { none, ok, warn, bad }

class StatusRow extends StatelessWidget {
  const StatusRow({
    super.key,
    required this.label,
    required this.value,
    this.status = RowStatus.none,
  });

  final String label;
  final String value;
  final RowStatus status;

  Color? _dot() {
    switch (status) {
      case RowStatus.ok:
        return Colors.green;
      case RowStatus.warn:
        return Colors.orange;
      case RowStatus.bad:
        return Colors.red;
      case RowStatus.none:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final dot = _dot();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (dot != null) ...[
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: CircleAvatar(radius: 5, backgroundColor: dot),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            flex: 4,
            child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
          ),
          Expanded(
            flex: 5,
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(fontFamily: 'monospace'),
            ),
          ),
        ],
      ),
    );
  }
}

class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold)),
            const Divider(),
            ...children,
          ],
        ),
      ),
    );
  }
}

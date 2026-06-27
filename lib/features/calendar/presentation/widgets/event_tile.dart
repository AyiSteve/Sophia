/// Purpose: Reusable list tile that renders a single [CalendarEvent].
/// Responsibilities: Presentation only — format and display one event.
/// Dependencies: flutter, calendar entity.
library;

import 'package:flutter/material.dart';

import '../../../../core/datetime/date_formatting.dart';
import '../../domain/entities/calendar_event.dart';

class EventTile extends StatelessWidget {
  const EventTile({super.key, required this.event, this.onTap});

  final CalendarEvent event;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: const Icon(Icons.event),
      title: Text(event.title),
      subtitle: Text(_subtitle()),
      trailing: onTap == null ? null : const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }

  String _subtitle() {
    if (event.allDay) return 'All day · ${event.start.ymd}';
    return '${event.start.ymd} · ${event.start.hm}–${event.end.hm}';
  }
}

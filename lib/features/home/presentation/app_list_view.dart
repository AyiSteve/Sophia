/// Purpose: The "APP" tab — a searchable list of Sophie's feature areas
/// (Calendar, Gmail, Tasks, Documents, Archive). Tapping one opens it full-screen.
/// Responsibilities: filter + render the feature list; push the chosen feature.
/// Dependencies: flutter, the feature views.
library;

import 'package:flutter/material.dart';

import '../../../app/greeting_header.dart';
import '../../archive/presentation/archive_view.dart';
import '../../calendar/presentation/calendar_view.dart';
import '../../documents/presentation/documents_view.dart';
import '../../gmail/presentation/gmail_view.dart';
import '../../goals/presentation/goals_view.dart';
import '../../tasks/presentation/tasks_view.dart';

class _Feature {
  const _Feature(this.title, this.subtitle, this.icon, this.color, this.builder);
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final WidgetBuilder builder;
}

final List<_Feature> _features = [
  _Feature('Goals', 'Turn goals into living plans', Icons.flag,
      const Color(0xFF7C4DFF), (_) => const GoalsView()),
  _Feature('Calendar', 'Events, meetings, reminders', Icons.calendar_month,
      const Color(0xFF4285F4), (_) => const CalendarView()),
  _Feature('Gmail', 'Inbox, sent, compose', Icons.mail_outline,
      const Color(0xFFEA4335), (_) => const GmailView()),
  _Feature('Tasks', 'Your to-dos', Icons.checklist, const Color(0xFF34A853),
      (_) => const TasksView()),
  _Feature('Documents', 'Google Docs', Icons.description,
      const Color(0xFF4285F4), (_) => const DocumentsView()),
  _Feature('Archive', 'Saved photos, videos & files', Icons.folder_special,
      const Color(0xFFFBBC05), (_) => const ArchiveView()),
];

class AppListView extends StatefulWidget {
  const AppListView({super.key});

  @override
  State<AppListView> createState() => _AppListViewState();
}

class _AppListViewState extends State<AppListView> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final visible = _features
        .where((f) => f.title.toLowerCase().contains(_query.toLowerCase()))
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        const GreetingHeader(),
        TextField(
          onChanged: (v) => setState(() => _query = v),
          decoration: InputDecoration(
            hintText: 'Search',
            prefixIcon: const Icon(Icons.search),
            filled: true,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
            contentPadding: EdgeInsets.zero,
          ),
        ),
        const SizedBox(height: 12),
        for (final f in visible) _FeatureTile(feature: f),
        if (visible.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 48),
            child: Center(child: Text('No matches.')),
          ),
      ],
    );
  }
}

class _FeatureTile extends StatelessWidget {
  const _FeatureTile({required this.feature});

  final _Feature feature;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: CircleAvatar(
          backgroundColor: feature.color.withOpacity(0.15),
          child: Icon(feature.icon, color: feature.color),
        ),
        title: Text(feature.title,
            style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(feature.subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => Scaffold(
              appBar: AppBar(title: Text(feature.title)),
              body: feature.builder(context),
            ),
          ),
        ),
      ),
    );
  }
}

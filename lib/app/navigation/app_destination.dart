/// Purpose: Enumerates the top-level destinations reachable from the drawer.
/// Responsibilities: Pair each destination with its title and icon.
/// Dependencies: flutter (IconData only).
library;

import 'package:flutter/material.dart';

enum AppDestination {
  assistant('Sophie', Icons.auto_awesome),
  tasks('Tasks', Icons.checklist),
  calendar('Calendar', Icons.calendar_month),
  documents('Documents', Icons.description),
  gmail('Gmail', Icons.mail_outline),
  archive('Archive', Icons.folder_special),
  profile('Profile', Icons.person);

  const AppDestination(this.title, this.icon);

  final String title;
  final IconData icon;
}

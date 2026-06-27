/// Purpose: Profile screen body — account info, connected services, sign out.
/// Responsibilities: Render the signed-in user and account actions.
/// Dependencies: flutter, flutter_riverpod, auth providers.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/developer_access.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../developer/presentation/developer_screen.dart';
import '../../feedback/presentation/feedback_screen.dart';
import '../../personalization/presentation/onboarding_screen.dart';
import '../../personalization/presentation/personalization_providers.dart';

class ProfileView extends ConsumerWidget {
  const ProfileView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authStateProvider).valueOrNull;
    final profile = ref.watch(userProfileProvider).valueOrNull;
    // Developer mode is for Sophie builders only — allowlisted accounts, or any
    // debug build (running from source = a builder's machine).
    final isDeveloper = isDeveloperEmail(user?.email) || kDebugMode;

    return ListView(
      children: [
        const SizedBox(height: 8),
        ListTile(
          // Hidden developer access: long-press the header. Builders only.
          onLongPress:
              isDeveloper ? () => openDeveloperScreen(context) : null,
          leading: CircleAvatar(
            radius: 28,
            backgroundImage:
                user?.photoUrl != null ? NetworkImage(user!.photoUrl!) : null,
            child: user?.photoUrl == null ? const Icon(Icons.person) : null,
          ),
          title: Text(user?.displayName ?? 'Signed in'),
          subtitle: Text(user?.email ?? user?.uid ?? ''),
        ),
        // Visible affordance for builders only (allowlisted account or debug).
        if (isDeveloper)
          ListTile(
            leading: const Icon(Icons.bug_report_outlined),
            title: const Text('Developer · Debug'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => openDeveloperScreen(context),
          ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.tune),
          title: const Text('Personalize Sophie'),
          subtitle: const Text('How Sophie helps you, and what it remembers'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => openPersonalization(context, profile),
        ),
        ListTile(
          leading: const Icon(Icons.bug_report_outlined),
          title: const Text('Report a bug'),
          subtitle: const Text('Send feedback with app diagnostics (no private content)'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => openFeedback(context),
        ),
        const Divider(),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text('Connected services',
              style: TextStyle(fontWeight: FontWeight.bold)),
        ),
        const ListTile(
          leading: Icon(Icons.event),
          title: Text('Google Calendar'),
          trailing: Icon(Icons.check_circle, color: Colors.green),
        ),
        const ListTile(
          leading: Icon(Icons.description),
          title: Text('Google Docs & Drive'),
          trailing: Icon(Icons.check_circle, color: Colors.green),
        ),
        const ListTile(
          leading: Icon(Icons.mail_outline),
          title: Text('Gmail'),
          trailing: Icon(Icons.check_circle, color: Colors.green),
        ),
        const Divider(),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text('AI assistant',
              style: TextStyle(fontWeight: FontWeight.bold)),
        ),
        const ListTile(
          leading: Icon(Icons.auto_awesome),
          title: Text('Claude'),
          subtitle: Text('Included with your Sophie account'),
          trailing: Icon(Icons.check_circle, color: Colors.green),
        ),
        const Divider(),
        Padding(
          padding: const EdgeInsets.all(16),
          child: OutlinedButton.icon(
            onPressed: () =>
                ref.read(authControllerProvider.notifier).signOut(),
            icon: const Icon(Icons.logout),
            label: const Text('Sign out'),
          ),
        ),
      ],
    );
  }
}

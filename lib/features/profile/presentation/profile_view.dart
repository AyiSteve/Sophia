/// Purpose: Profile screen body — account info, connected services, sign out.
/// Responsibilities: Render the signed-in user and account actions.
/// Dependencies: flutter, flutter_riverpod, auth providers.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/greeting_header.dart';
import '../../../core/config/developer_access.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../developer/presentation/developer_screen.dart';
import '../../feedback/presentation/feedback_screen.dart';
import '../../location/data/location_service.dart';
import '../../personalization/presentation/memories_screen.dart';
import '../../personalization/presentation/onboarding_screen.dart';
import '../../personalization/presentation/personalization_providers.dart';
import '../../privacy/presentation/ai_access_providers.dart';
import '../../security/presentation/security_providers.dart';
import '../../subscription/domain/subscription.dart';
import '../../subscription/presentation/paywall_screen.dart';
import '../../subscription/presentation/subscription_providers.dart';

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
      padding: const EdgeInsets.only(bottom: 8),
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: GreetingHeader(),
        ),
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
          leading: const Icon(Icons.auto_awesome),
          title: const Text('What Sophie knows about you'),
          subtitle: const Text('Likes, routines & preferences she has learned'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => openMemories(context),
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
          subtitle: Text('Powers Sophie\'s chat & assistant features'),
          trailing: Icon(Icons.check_circle, color: Colors.green),
        ),
        Builder(builder: (context) {
          final tier = ref.watch(subscriptionProvider).valueOrNull ??
              SubscriptionTier.none;
          return ListTile(
            leading: const Icon(Icons.workspace_premium_outlined),
            title: Text('Plan · ${tier.label}'),
            subtitle: Text(tier.unlocksAi
                ? '${tier.priceLabel} · Sophie unlocked'
                : 'Subscribe to unlock chat & AI'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => openPaywall(context),
          );
        }),
        const Divider(),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Text("Sophie's access",
              style: TextStyle(fontWeight: FontWeight.bold)),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 2, 16, 4),
          child: Text(
            'Turn a service off to stop Sophie (Claude) from reading or '
            'changing it.',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ),
        const _AiAccessSwitches(),
        const Divider(),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Text('Security',
              style: TextStyle(fontWeight: FontWeight.bold)),
        ),
        const _AppLockSwitch(),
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

/// Per-service switches controlling what Sophie's AI may read/act on.
class _AiAccessSwitches extends ConsumerWidget {
  const _AiAccessSwitches();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final access = ref.watch(aiAccessProvider).valueOrNull;
    if (access == null) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final controller = ref.read(aiAccessProvider.notifier);

    Widget tile(AiService service, IconData icon, String label, bool value) {
      return SwitchListTile(
        secondary: Icon(icon),
        title: Text(label),
        value: value,
        onChanged: (on) => controller.setService(service, on),
      );
    }

    return Column(
      children: [
        tile(AiService.calendar, Icons.event, 'Calendar', access.calendar),
        tile(AiService.gmail, Icons.mail_outline, 'Gmail', access.gmail),
        tile(AiService.tasks, Icons.check_circle_outline, 'Tasks', access.tasks),
        tile(AiService.documents, Icons.description, 'Documents',
            access.documents),
        tile(AiService.sheets, Icons.table_chart, 'Sheets', access.sheets),
        tile(AiService.archive, Icons.folder_special, 'Archive',
            access.archive),
        // Location asks the OS for permission the first time it's turned on.
        SwitchListTile(
          secondary: const Icon(Icons.location_on_outlined),
          title: const Text('Location'),
          subtitle: const Text('Local weather, nearby places & plans'),
          value: access.location,
          onChanged: (on) async {
            if (!on) {
              controller.setService(AiService.location, false);
              return;
            }
            final result =
                await ref.read(locationServiceProvider).requestAndFetch();
            final failure = result.failureOrNull;
            if (failure == null) {
              controller.setService(AiService.location, true);
            } else if (context.mounted) {
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(failure.message)));
            }
          },
        ),
      ],
    );
  }
}

/// Toggle for the Face ID / passcode app lock.
class _AppLockSwitch extends ConsumerWidget {
  const _AppLockSwitch();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(appLockEnabledProvider).valueOrNull;
    return SwitchListTile(
      secondary: const Icon(Icons.lock_outline),
      title: const Text('Require Face ID / passcode'),
      subtitle: const Text('Lock Sophie when opened or returning to it'),
      value: enabled ?? true,
      onChanged: enabled == null
          ? null
          : (on) => ref.read(appLockEnabledProvider.notifier).setEnabled(on),
    );
  }
}

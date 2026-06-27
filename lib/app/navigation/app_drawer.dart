/// Purpose: Navigation drawer opened from the top-left hamburger icon.
/// Responsibilities: Show the user header, list destinations, sign out.
/// Selecting a destination notifies the shell and closes the drawer.
/// Dependencies: flutter, flutter_riverpod, auth providers, AppDestination.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/presentation/auth_providers.dart';
import 'app_destination.dart';

class AppDrawer extends ConsumerWidget {
  const AppDrawer({
    super.key,
    required this.current,
    required this.onSelect,
  });

  final AppDestination current;
  final ValueChanged<AppDestination> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authStateProvider).valueOrNull;

    return Drawer(
      child: SafeArea(
        child: Column(
          children: [
            UserAccountsDrawerHeader(
              accountName: Text(user?.displayName ?? 'Sophie'),
              accountEmail: Text(user?.email ?? ''),
              currentAccountPicture: CircleAvatar(
                backgroundImage: user?.photoUrl != null
                    ? NetworkImage(user!.photoUrl!)
                    : null,
                child: user?.photoUrl == null
                    ? const Icon(Icons.person, size: 32)
                    : null,
              ),
            ),
            for (final destination in AppDestination.values)
              ListTile(
                leading: Icon(destination.icon),
                title: Text(destination.title),
                selected: destination == current,
                onTap: () {
                  Navigator.of(context).pop();
                  onSelect(destination);
                },
              ),
            const Spacer(),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.logout),
              title: const Text('Sign out'),
              onTap: () {
                Navigator.of(context).pop();
                ref.read(authControllerProvider.notifier).signOut();
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Purpose: Sign-in screen — the entry point when no user is authenticated.
/// Responsibilities: Render the Google sign-in button and surface auth errors.
/// Must not contain auth logic (delegates to [AuthController]).
/// Dependencies: flutter, flutter_riverpod, auth_providers, core Failure.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/result/failure.dart';
import 'auth_providers.dart';

class SignInScreen extends ConsumerWidget {
  const SignInScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authControllerProvider);
    final isLoading = authState.isLoading;

    // Surface sign-in failures as a snackbar.
    ref.listen(authControllerProvider, (_, next) {
      if (next case AsyncError(:final error)) {
        final message = error is Failure ? error.message : error.toString();
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(SnackBar(content: Text(message)));
      }
    });

    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.hub_outlined, size: 72),
              const SizedBox(height: 16),
              Text('Sophie', style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 8),
              Text(
                'Your life, in one place.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 40),
              FilledButton.icon(
                onPressed: isLoading
                    ? null
                    : () =>
                        ref.read(authControllerProvider.notifier).signInWithGoogle(),
                icon: isLoading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.login),
                label: const Text('Continue with Google'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

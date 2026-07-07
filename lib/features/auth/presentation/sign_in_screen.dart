/// Purpose: Welcome / sign-in screen — the single entry point. Google is the
/// only way in (no email/password, Apple, guest, or sign-up). Clean + minimal.
/// Responsibilities: render the welcome content + "Continue with Google";
/// surface auth errors. No auth logic (delegates to [AuthController]).
/// Dependencies: flutter, flutter_riverpod, url_launcher, auth providers.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/result/failure.dart';
import 'auth_providers.dart';

const String _termsUrl = 'https://sophie.app/terms';
const String _privacyUrl = 'https://sophie.app/privacy';

class SignInScreen extends ConsumerWidget {
  const SignInScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isLoading = ref.watch(authControllerProvider).isLoading;

    ref.listen(authControllerProvider, (_, next) {
      if (next case AsyncError(:final error)) {
        final message = error is Failure ? error.message : error.toString();
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(SnackBar(content: Text(message)));
      }
    });

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 24, 28, 24),
          child: Column(
            children: [
              const Spacer(flex: 3),
              // Logo
              Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [scheme.primary, scheme.tertiary],
                  ),
                  borderRadius: BorderRadius.circular(28),
                ),
                child:
                    Icon(Icons.auto_awesome, size: 46, color: scheme.onPrimary),
              ),
              const SizedBox(height: 24),
              Text('Sophie',
                  style: Theme.of(context).textTheme.displaySmall?.copyWith(
                      fontWeight: FontWeight.bold, letterSpacing: -0.5)),
              const SizedBox(height: 6),
              Text('Your AI Life Manager',
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w500,
                      color: scheme.primary)),
              const SizedBox(height: 18),
              Text(
                'Sophie helps you organize your calendar, documents, reminders, '
                'and tasks — powered by your Google Workspace.',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 15, height: 1.5, color: scheme.onSurfaceVariant),
              ),
              const Spacer(flex: 4),
              // Continue with Google — the only sign-in path.
              SizedBox(
                width: double.infinity,
                height: 56,
                child: FilledButton(
                  onPressed: isLoading
                      ? null
                      : () => ref
                          .read(authControllerProvider.notifier)
                          .signInWithGoogle(),
                  style: FilledButton.styleFrom(
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                  ),
                  child: isLoading
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.4),
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _GoogleG(size: 20, onColor: scheme.onPrimary),
                            const SizedBox(width: 12),
                            const Text('Continue with Google',
                                style: TextStyle(
                                    fontSize: 17, fontWeight: FontWeight.w600)),
                          ],
                        ),
                ),
              ),
              const SizedBox(height: 18),
              _LegalLinks(color: scheme.onSurfaceVariant),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}

/// A small "G" mark for the Google button (no external asset needed).
class _GoogleG extends StatelessWidget {
  const _GoogleG({required this.size, required this.onColor});

  final double size;
  final Color onColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: onColor,
        borderRadius: BorderRadius.circular(4),
      ),
      alignment: Alignment.center,
      child: Text('G',
          style: TextStyle(
              fontSize: size * 0.72,
              fontWeight: FontWeight.bold,
              color: Theme.of(context).colorScheme.primary,
              height: 1.0)),
    );
  }
}

class _LegalLinks extends StatelessWidget {
  const _LegalLinks({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    final base = TextStyle(fontSize: 12, color: color);
    final link = base.copyWith(
        decoration: TextDecoration.underline, fontWeight: FontWeight.w500);
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('By continuing you agree to our ', style: base),
        GestureDetector(
          onTap: () => _open(_termsUrl),
          child: Text('Terms of Service', style: link),
        ),
        Text(' and ', style: base),
        GestureDetector(
          onTap: () => _open(_privacyUrl),
          child: Text('Privacy Policy', style: link),
        ),
      ],
    );
  }

  Future<void> _open(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }
}

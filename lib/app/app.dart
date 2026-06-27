/// Purpose: Root widget — theme + auth-gated routing between sign-in and home.
/// Responsibilities: Watch auth state and show the right top-level screen.
/// Dependencies: flutter, flutter_riverpod, auth + home presentation.
library;

import 'package:flutter/material.dart';
import 'package:flutter_quill/translations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/auth/presentation/auth_providers.dart';
import '../features/auth/presentation/sign_in_screen.dart';
import '../features/personalization/presentation/onboarding_screen.dart';
import '../features/personalization/presentation/personalization_providers.dart';
import 'main_shell.dart';

class SophieApp extends ConsumerWidget {
  const SophieApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authStateProvider);

    return MaterialApp(
      title: 'Sophie',
      debugShowCheckedModeBanner: false,
      // Required by flutter_quill (rich-text editor) widgets.
      localizationsDelegates: FlutterQuillLocalizations.localizationsDelegates,
      supportedLocales: FlutterQuillLocalizations.supportedLocales,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF6750A4)),
        useMaterial3: true,
      ),
      home: authState.when(
        loading: () => const _Splash(),
        error: (e, _) => Scaffold(body: Center(child: Text('Startup error: $e'))),
        data: (user) =>
            user == null ? const SignInScreen() : const _OnboardingGate(),
      ),
    );
  }
}

/// Shows onboarding the first time, then the app. Fails open (to the app) if
/// the profile can't be read, so a storage hiccup never locks the user out.
class _OnboardingGate extends ConsumerWidget {
  const _OnboardingGate();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(userProfileProvider);
    return profile.when(
      loading: () => const _Splash(),
      error: (_, __) => const MainShell(),
      data: (p) => p == null ? const OnboardingScreen() : const MainShell(),
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));
}

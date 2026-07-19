/// Purpose: Root widget — theme + auth-gated routing between sign-in and home.
/// Responsibilities: Watch auth state and show the right top-level screen.
/// Dependencies: flutter, flutter_riverpod, auth + home presentation.
library;

import 'package:flutter/material.dart';
import 'package:flutter_quill/translations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/auth/presentation/auth_providers.dart';
import '../features/auth/presentation/sign_in_screen.dart';
import '../features/security/presentation/app_lock_gate.dart';
import 'main_shell.dart';
import 'sky.dart';

/// App-wide messenger so background work (e.g. saving a shared link) can show a
/// snackbar without a BuildContext.
final rootScaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

/// Shows a brief app-wide snackbar from anywhere (no-op if no UI is mounted).
void showAppSnack(String message) {
  rootScaffoldMessengerKey.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

class SophieApp extends ConsumerWidget {
  const SophieApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authStateProvider);

    return MaterialApp(
      title: 'Sophie',
      scaffoldMessengerKey: rootScaffoldMessengerKey,
      debugShowCheckedModeBanner: false,
      // Required by flutter_quill (rich-text editor) widgets.
      localizationsDelegates: FlutterQuillLocalizations.localizationsDelegates,
      supportedLocales: FlutterQuillLocalizations.supportedLocales,
      theme: ThemeData(
        colorScheme: sophieLightScheme,
        scaffoldBackgroundColor: sophieDayBackground,
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: sophieDarkScheme,
        scaffoldBackgroundColor: sophieNightBackground,
        useMaterial3: true,
      ),
      themeMode: ThemeMode.system,
      home: authState.when(
        loading: () => const _Splash(),
        error: (e, _) => Scaffold(body: Center(child: Text('Startup error: $e'))),
        // Sign in → straight into the app (no onboarding form). Personalizing
        // Sophie is optional, from Profile. Lock guards the signed-in app.
        data: (user) => user == null
            ? const SignInScreen()
            : const AppLockGate(child: MainShell()),
      ),
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));
}

/// Purpose: Gate that requires Face ID / passcode before revealing [child], and
/// re-locks whenever the app leaves the foreground — which also hides content
/// from the iOS app-switcher preview.
/// Responsibilities: drive local_auth; track locked state across the app
/// lifecycle; fail safe (allow through only when the device has no auth set up).
/// Dependencies: flutter, flutter_riverpod, local_auth, security providers.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';

import 'security_providers.dart';

class AppLockGate extends ConsumerStatefulWidget {
  const AppLockGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends ConsumerState<AppLockGate>
    with WidgetsBindingObserver {
  final LocalAuthentication _auth = LocalAuthentication();
  bool _unlocked = false;
  bool _authInProgress = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _authenticate());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
        // Re-lock the moment we leave the foreground (also blurs the preview).
        if (_unlocked && mounted) setState(() => _unlocked = false);
      case AppLifecycleState.resumed:
        _authenticate();
      case AppLifecycleState.detached:
        break;
    }
  }

  Future<void> _authenticate() async {
    if (_authInProgress || _unlocked) return;
    _authInProgress = true;
    try {
      final enabled = await ref.read(appLockEnabledProvider.future);
      if (!enabled) {
        _unlocked = true;
        return;
      }
      // If the device has no biometrics AND no passcode, we cannot enforce a
      // lock — allow through rather than trapping the user.
      final supported = await _auth.isDeviceSupported();
      if (!supported) {
        _unlocked = true;
        return;
      }
      final ok = await _auth.authenticate(
        localizedReason: 'Unlock Sophie',
        options: const AuthenticationOptions(
          stickyAuth: true,
          biometricOnly: false, // allow device passcode fallback
        ),
      );
      if (ok) _unlocked = true;
    } catch (_) {
      // Stay locked; the user can tap "Unlock" to retry.
    } finally {
      _authInProgress = false;
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = ref.watch(appLockEnabledProvider).valueOrNull;
    if (enabled == false || _unlocked) return widget.child;
    return _LockScreen(busy: _authInProgress, onUnlock: _authenticate);
  }
}

class _LockScreen extends StatelessWidget {
  const _LockScreen({required this.busy, required this.onUnlock});

  final bool busy;
  final VoidCallback onUnlock;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.lock_outline, size: 56),
            const SizedBox(height: 16),
            const Text('Sophie is locked',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            const Text('Unlock with Face ID or your passcode.'),
            const SizedBox(height: 24),
            busy
                ? const CircularProgressIndicator()
                : FilledButton.icon(
                    onPressed: onUnlock,
                    icon: const Icon(Icons.lock_open),
                    label: const Text('Unlock'),
                  ),
          ],
        ),
      ),
    );
  }
}

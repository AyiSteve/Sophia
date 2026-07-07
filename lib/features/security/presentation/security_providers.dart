/// Purpose: Riverpod wiring for device security settings (app lock).
/// Responsibilities: expose the store and the app-lock flag + a toggle.
/// Dependencies: flutter_riverpod, security data.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/security_settings_store.dart';

final securitySettingsStoreProvider =
    Provider<SecuritySettingsStore>((ref) => const SecuritySettingsStore());

/// Whether the Face ID / passcode app lock is enabled (default ON).
final appLockEnabledProvider =
    AsyncNotifierProvider<AppLockController, bool>(AppLockController.new);

class AppLockController extends AsyncNotifier<bool> {
  @override
  Future<bool> build() =>
      ref.read(securitySettingsStoreProvider).isAppLockEnabled();

  Future<void> setEnabled(bool enabled) async {
    state = AsyncData(enabled);
    await ref.read(securitySettingsStoreProvider).setAppLockEnabled(enabled);
  }
}

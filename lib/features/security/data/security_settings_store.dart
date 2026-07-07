/// Purpose: Device-level security preferences (currently: the app-lock toggle).
/// Stored globally (not per-uid) since the lock guards the whole app before
/// sign-in is even known. Defaults to OFF (opt-in via Profile → Security).
/// Responsibilities: read/write the app-lock flag.
/// Dependencies: hardened secure storage.
library;

import '../../../core/secure/secure_storage.dart';

class SecuritySettingsStore {
  const SecuritySettingsStore();

  static const String _appLockKey = 'app_lock_enabled';

  /// Whether a Face ID / passcode prompt is required to open Sophie.
  Future<bool> isAppLockEnabled() async {
    final raw = await appSecureStorage.read(key: _appLockKey);
    return raw == null ? false : raw == 'true'; // default OFF (opt-in)
  }

  Future<void> setAppLockEnabled(bool enabled) =>
      appSecureStorage.writeSecure(_appLockKey, '$enabled');
}

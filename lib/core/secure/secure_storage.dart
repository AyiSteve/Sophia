/// Purpose: One hardened [FlutterSecureStorage] configuration for all of
/// Sophie's at-rest secrets (OAuth-adjacent data, personalization, AI-access
/// switches). Centralizing it guarantees every store gets the same protection.
/// Responsibilities: expose a single configured storage instance.
/// Dependencies: flutter_secure_storage.
///
/// Hardening choices:
///  - iOS: `first_unlock_this_device` — data is unreadable until the device is
///    first unlocked after boot, and `ThisDevice` keeps it OUT of iCloud
///    Keychain sync and encrypted backups (it cannot be restored onto another
///    device). `synchronizable: false` reinforces no-iCloud-sync.
///  - Android: the plugin's current default uses AES ciphers automatically.
library;

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Shared, hardened secure storage. Use this everywhere instead of constructing
/// `FlutterSecureStorage()` directly with default options.
const FlutterSecureStorage appSecureStorage = FlutterSecureStorage(
  iOptions: IOSOptions(
    accessibility: KeychainAccessibility.first_unlock_this_device,
    synchronizable: false,
  ),
);

/// Default-options storage used ONLY to clear legacy items. Items written before
/// the hardened accessibility existed live under the default accessibility, and
/// a delete query must use matching options to find them.
const FlutterSecureStorage _legacyStorage = FlutterSecureStorage();

extension HardenedWrite on FlutterSecureStorage {
  /// Writes [value] for [key] reliably. iOS returns errSecDuplicateItem (-25299)
  /// if an item written under a DIFFERENT Keychain accessibility already exists,
  /// so we ALWAYS clear any prior item — under both the legacy (default) and the
  /// hardened options — before writing fresh. After both deletes no item exists,
  /// so the write can never hit the duplicate error.
  Future<void> writeSecure(String key, String value) async {
    await _legacyStorage.delete(key: key); // legacy (default accessibility)
    await delete(key: key); // hardened accessibility, if any
    await write(key: key, value: value);
  }
}

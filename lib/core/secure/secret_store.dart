/// Purpose: Thin wrapper over flutter_secure_storage for client-side secrets
/// (e.g. the Anthropic API key). Keychain-backed on iOS.
/// Responsibilities: read/write/delete named secrets. No business logic.
/// Dependencies: flutter_secure_storage.
library;

import 'secure_storage.dart';

/// Known secret keys.
class SecretKeys {
  SecretKeys._();
  static const String anthropicApiKey = 'anthropic_api_key';
}

class SecretStore {
  const SecretStore();

  static const _storage = appSecureStorage;

  Future<String?> read(String key) => _storage.read(key: key);

  Future<void> write(String key, String value) =>
      _storage.writeSecure(key, value);

  Future<void> delete(String key) => _storage.delete(key: key);
}

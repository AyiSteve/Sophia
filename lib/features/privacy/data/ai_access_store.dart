/// Purpose: Per-user on-device storage for the AI access switches (Keychain).
/// Responsibilities: load/save the signed-in user's [AiAccessSettings].
/// Dependencies: firebase_auth (uid namespace), flutter_secure_storage.
library;

import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/secure/secure_storage.dart';
import '../domain/ai_access_settings.dart';

class AiAccessStore {
  AiAccessStore(this._auth);

  final FirebaseAuth _auth;
  static const _storage = appSecureStorage;

  String? get _uid => _auth.currentUser?.uid;

  /// Loads the settings (defaults to all-enabled when nothing is stored).
  Future<AiAccessSettings> load() async {
    final uid = _uid;
    if (uid == null) return const AiAccessSettings();
    final raw = await _storage.read(key: 'ai_access_$uid');
    if (raw == null) return const AiAccessSettings();
    try {
      return AiAccessSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const AiAccessSettings();
    }
  }

  Future<void> save(AiAccessSettings settings) async {
    final uid = _uid;
    if (uid == null) return;
    await _storage.writeSecure('ai_access_$uid', jsonEncode(settings.toJson()));
  }
}

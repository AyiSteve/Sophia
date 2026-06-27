/// Purpose: Per-user storage for the onboarding profile and Sophie's memory
/// (durable facts/preferences it learns over time). On-device for now (Keychain);
/// a later swap to Firestore would sync this across devices.
/// Responsibilities: load/save profile; load/append memory notes (per user).
/// Dependencies: firebase_auth (for the uid namespace), flutter_secure_storage.
library;

import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../domain/user_profile.dart';

class PersonalizationStore {
  PersonalizationStore(this._auth);

  final FirebaseAuth _auth;
  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  /// Keep the most recent N memories so the prompt (and cost) stays bounded.
  static const int _memoryCap = 40;

  String? get _uid => _auth.currentUser?.uid;

  Future<UserProfile?> loadProfile() async {
    final uid = _uid;
    if (uid == null) return null;
    final raw = await _storage.read(key: 'profile_$uid');
    if (raw == null) return null;
    try {
      return UserProfile.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveProfile(UserProfile profile) async {
    final uid = _uid;
    if (uid == null) return;
    await _storage.write(key: 'profile_$uid', value: jsonEncode(profile.toJson()));
  }

  Future<List<String>> loadMemories() async {
    final uid = _uid;
    if (uid == null) return const [];
    final raw = await _storage.read(key: 'memories_$uid');
    if (raw == null) return const [];
    try {
      return (jsonDecode(raw) as List).map((e) => e.toString()).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> addMemory(String note) async {
    final uid = _uid;
    if (uid == null) return;
    final trimmed = note.trim();
    if (trimmed.isEmpty) return;
    final current = await loadMemories();
    if (current.contains(trimmed)) return; // avoid duplicates
    final updated = [...current, trimmed];
    final capped = updated.length > _memoryCap
        ? updated.sublist(updated.length - _memoryCap)
        : updated;
    await _storage.write(key: 'memories_$uid', value: jsonEncode(capped));
  }
}

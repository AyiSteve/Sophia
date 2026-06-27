/// Purpose: Per-user on-device storage for tasks (Keychain). A later swap to
/// Firestore would sync them across devices (the architecture's plan).
/// Responsibilities: load/save the task list for the signed-in user.
/// Dependencies: firebase_auth (uid namespace), flutter_secure_storage.
library;

import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../domain/entities/task.dart';

class TaskStore {
  TaskStore(this._auth);

  final FirebaseAuth _auth;
  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  String? get _uid => _auth.currentUser?.uid;

  Future<List<Task>> loadAll() async {
    final uid = _uid;
    if (uid == null) return const [];
    final raw = await _storage.read(key: 'tasks_$uid');
    if (raw == null) return const [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) => Task.fromJson((e as Map).cast<String, dynamic>()))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveAll(List<Task> tasks) async {
    final uid = _uid;
    if (uid == null) return;
    await _storage.write(
      key: 'tasks_$uid',
      value: jsonEncode([for (final t in tasks) t.toJson()]),
    );
  }
}

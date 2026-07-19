/// Purpose: Durable, per-user store for what Sophie has learned about the
/// account holder (users/{uid}/memory/{id} in Firestore). Syncs across devices
/// and compounds over time — the longitudinal model that makes Sophie personal.
/// Responsibilities: list / add (deduped) / delete memories for the signed-in
/// user; namespaced by uid.
/// Dependencies: cloud_firestore, firebase_auth, core Result.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/google_providers.dart';
import '../../../core/result/failure.dart';
import '../../../core/result/result.dart';
import '../domain/user_memory.dart';

final memoryStoreProvider = Provider<MemoryStore>(
  (ref) => MemoryStore(
    ref.watch(firebaseAuthProvider),
    ref.watch(firebaseFirestoreProvider),
  ),
);

class MemoryStore {
  MemoryStore(this._auth, this._firestore);

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  /// Keep the most recent N so the model prompt (and cost) stays bounded.
  static const int _cap = 60;

  CollectionReference<Map<String, dynamic>>? get _collection {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return null;
    return _firestore.collection('users').doc(uid).collection('memory');
  }

  /// All memories, newest first.
  Future<Result<List<UserMemory>>> list() async {
    final col = _collection;
    if (col == null) return const Success(<UserMemory>[]);
    try {
      final snap = await col.get();
      final items = [for (final d in snap.docs) UserMemory.fromJson(d.data())]
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return Success(items);
    } catch (e) {
      return Err(NetworkFailure('Could not load what Sophie remembers: $e'));
    }
  }

  /// Saves a new memory, skipping near-duplicate text (case-insensitive).
  Future<Result<UserMemory?>> add(String text, MemoryCategory category) async {
    final col = _collection;
    final trimmed = text.trim();
    if (col == null || trimmed.isEmpty) return const Success(null);
    try {
      final existing = (await list()).valueOrNull ?? const [];
      if (existing
          .any((m) => m.text.toLowerCase() == trimmed.toLowerCase())) {
        return const Success(null); // already known
      }
      final memory = UserMemory(
        id: 'm${DateTime.now().microsecondsSinceEpoch}',
        text: trimmed,
        category: category,
        createdAt: DateTime.now(),
      );
      await col.doc(memory.id).set(memory.toJson());
      // Trim to the cap (oldest first).
      if (existing.length + 1 > _cap) {
        final overflow = existing.reversed
            .take(existing.length + 1 - _cap)
            .toList();
        for (final old in overflow) {
          await col.doc(old.id).delete();
        }
      }
      return Success(memory);
    } catch (e) {
      return Err(NetworkFailure('Could not save that memory: $e'));
    }
  }

  Future<Result<void>> delete(String id) async {
    final col = _collection;
    if (col == null) return const Success(null);
    try {
      await col.doc(id).delete();
      return const Success(null);
    } catch (e) {
      return Err(NetworkFailure('Could not remove that memory: $e'));
    }
  }
}

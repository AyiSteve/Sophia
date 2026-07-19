/// Purpose: Durable, per-user store for LifeItems (users/{uid}/items/{id} in
/// Firestore) — the collection at the center of "the place where everything
/// important ends up". Additive: a brand-new collection; existing data is
/// untouched.
/// Responsibilities: list / watch / save / delete LifeItems for the signed-in
/// user; namespaced by uid.
/// Dependencies: cloud_firestore, firebase_auth, core Result.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/google_providers.dart';
import '../../../core/result/failure.dart';
import '../../../core/result/result.dart';
import '../domain/life_item.dart';

final lifeItemRepositoryProvider = Provider<LifeItemRepository>(
  (ref) => LifeItemRepository(
    ref.watch(firebaseAuthProvider),
    ref.watch(firebaseFirestoreProvider),
  ),
);

class LifeItemRepository {
  LifeItemRepository(this._auth, this._firestore);

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>>? get _collection {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return null;
    return _firestore.collection('users').doc(uid).collection('items');
  }

  /// All items, newest first. Optionally filter out archived.
  Future<Result<List<LifeItem>>> list({bool includeArchived = false}) async {
    final col = _collection;
    if (col == null) return const Err(AuthFailure('Sign in to see your items.'));
    try {
      final snap = await col.get();
      final items = [for (final d in snap.docs) LifeItem.fromJson(d.data())]
          .where((i) =>
              includeArchived || i.status != LifeItemStatus.archived)
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return Success(items);
    } catch (e) {
      return Err(NetworkFailure('Could not load your items: $e'));
    }
  }

  /// Live stream of items (newest first) — for reactive Inbox/Library.
  Stream<List<LifeItem>> watch() {
    final col = _collection;
    if (col == null) return const Stream.empty();
    return col.snapshots().map((snap) {
      final items = [for (final d in snap.docs) LifeItem.fromJson(d.data())]
          .where((i) => i.status != LifeItemStatus.archived)
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return items;
    });
  }

  Future<Result<LifeItem>> save(LifeItem item) async {
    final col = _collection;
    if (col == null) return const Err(AuthFailure('Sign in to save.'));
    try {
      await col.doc(item.id).set(item.toJson());
      return Success(item);
    } catch (e) {
      return Err(NetworkFailure('Could not save item: $e'));
    }
  }

  Future<Result<void>> delete(String id) async {
    final col = _collection;
    if (col == null) return const Err(AuthFailure('Sign in to remove.'));
    try {
      await col.doc(id).delete();
      return const Success(null);
    } catch (e) {
      return Err(NetworkFailure('Could not remove item: $e'));
    }
  }
}

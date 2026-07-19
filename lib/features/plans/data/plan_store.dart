/// Purpose: Per-user persistence of Active Plans + their steps, in Firestore
/// (users/{uid}/plans/{planId}) so they sync across the user's devices.
/// Responsibilities: list/create/save/delete plans for the signed-in user;
/// everything is namespaced by uid so no user sees another's data.
/// Dependencies: cloud_firestore, firebase_auth, core Result.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/google_providers.dart';
import '../../../core/result/failure.dart';
import '../../../core/result/result.dart';
import '../domain/entities/active_plan.dart';

final planStoreProvider = Provider<PlanStore>(
  (ref) => PlanStore(
    ref.watch(firebaseAuthProvider),
    ref.watch(firebaseFirestoreProvider),
  ),
);

class PlanStore {
  PlanStore(this._auth, this._firestore);

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  /// The current user's plans collection, or null when signed out.
  CollectionReference<Map<String, dynamic>>? get _collection {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return null;
    return _firestore.collection('users').doc(uid).collection('plans');
  }

  /// All plans; active first, then by newest.
  Future<Result<List<ActivePlan>>> list() async {
    final col = _collection;
    if (col == null) return const Err(AuthFailure('Sign in to view your plans.'));
    try {
      final snap = await col.get();
      final plans = [for (final d in snap.docs) ActivePlan.fromJson(d.data())];
      _sort(plans);
      return Success(plans);
    } catch (e) {
      return Err(NetworkFailure('Could not load plans: $e'));
    }
  }

  Future<Result<ActivePlan>> save(ActivePlan plan) async {
    final col = _collection;
    if (col == null) return const Err(AuthFailure('Sign in to save a plan.'));
    try {
      await col.doc(plan.id).set(plan.toJson());
      return Success(plan);
    } catch (e) {
      return Err(NetworkFailure('Could not save plan: $e'));
    }
  }

  Future<Result<void>> delete(String id) async {
    final col = _collection;
    if (col == null) return const Err(AuthFailure('Sign in to remove a plan.'));
    try {
      await col.doc(id).delete();
      return const Success(null);
    } catch (e) {
      return Err(NetworkFailure('Could not remove plan: $e'));
    }
  }

  void _sort(List<ActivePlan> plans) {
    int rank(PlanStatus s) => switch (s) {
          PlanStatus.active => 0,
          PlanStatus.completed => 1,
          PlanStatus.archived => 2,
        };
    plans.sort((a, b) {
      final r = rank(a.status) - rank(b.status);
      if (r != 0) return r;
      return b.createdAt.compareTo(a.createdAt);
    });
  }
}

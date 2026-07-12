/// Purpose: Per-user persistence of goals + their living plans, in Firestore
/// (users/{uid}/goals/{goalId}) so they sync across the user's devices.
/// Responsibilities: list/watch/create/update/delete goals for the signed-in
/// user; never leak another user's data (everything is namespaced by uid).
/// Dependencies: cloud_firestore, firebase_auth, core Result.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/google_providers.dart';
import '../../../core/result/failure.dart';
import '../../../core/result/result.dart';
import '../domain/entities/goal.dart';

final goalStoreProvider = Provider<GoalStore>(
  (ref) => GoalStore(
    ref.watch(firebaseAuthProvider),
    ref.watch(firebaseFirestoreProvider),
  ),
);

class GoalStore {
  GoalStore(this._auth, this._firestore);

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  /// The current user's goals collection, or null when signed out.
  CollectionReference<Map<String, dynamic>>? get _collection {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return null;
    return _firestore.collection('users').doc(uid).collection('goals');
  }

  /// All goals, newest first. Active goals surface ahead of achieved/archived.
  Future<Result<List<Goal>>> list() async {
    final col = _collection;
    if (col == null) return const Err(AuthFailure('Sign in to view your goals.'));
    try {
      final snap = await col.get();
      final goals = [for (final d in snap.docs) Goal.fromJson(d.data())];
      _sort(goals);
      return Success(goals);
    } catch (e) {
      return Err(NetworkFailure('Could not load goals: $e'));
    }
  }

  Future<Result<Goal>> create(Goal goal) async {
    final col = _collection;
    if (col == null) return const Err(AuthFailure('Sign in to add a goal.'));
    try {
      await col.doc(goal.id).set(goal.toJson());
      return Success(goal);
    } catch (e) {
      return Err(NetworkFailure('Could not save goal: $e'));
    }
  }

  /// Upserts the whole goal document (used after planning / editing / progress).
  Future<Result<Goal>> save(Goal goal) async {
    final col = _collection;
    if (col == null) return const Err(AuthFailure('Sign in to update a goal.'));
    try {
      await col.doc(goal.id).set(goal.toJson());
      return Success(goal);
    } catch (e) {
      return Err(NetworkFailure('Could not update goal: $e'));
    }
  }

  Future<Result<void>> delete(String id) async {
    final col = _collection;
    if (col == null) return const Err(AuthFailure('Sign in to remove a goal.'));
    try {
      await col.doc(id).delete();
      return const Success(null);
    } catch (e) {
      return Err(NetworkFailure('Could not remove goal: $e'));
    }
  }

  void _sort(List<Goal> goals) {
    int rank(GoalStatus s) => switch (s) {
          GoalStatus.active => 0,
          GoalStatus.achieved => 1,
          GoalStatus.archived => 2,
        };
    goals.sort((a, b) {
      final r = rank(a.status) - rank(b.status);
      if (r != 0) return r;
      return b.createdAt.compareTo(a.createdAt);
    });
  }
}

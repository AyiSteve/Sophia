/// Purpose: Per-user storage of the active subscription tier (on-device).
/// Responsibilities: load/save the tier. A real Apple In-App Purchase flow will
/// later set this from a verified transaction; for now the paywall sets it.
/// Dependencies: firebase_auth (uid namespace), hardened secure storage.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/google_providers.dart';
import '../../../core/secure/secure_storage.dart';
import '../domain/subscription.dart';

final subscriptionStoreProvider = Provider<SubscriptionStore>(
  (ref) => SubscriptionStore(
    ref.watch(firebaseAuthProvider),
    ref.watch(firebaseFirestoreProvider),
  ),
);

class SubscriptionStore {
  SubscriptionStore(this._auth, this._firestore);

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  String get _uid => _auth.currentUser?.uid ?? 'anon';

  /// Loads the active tier. The cloud value (set by the Stripe webhook) is
  /// authoritative; the on-device value is the dev mock fallback.
  Future<SubscriptionTier> load() async {
    final uid = _auth.currentUser?.uid;
    if (uid != null) {
      try {
        final snap = await _firestore.collection('users').doc(uid).get();
        final raw = snap.data()?['subscriptionTier'];
        final status = snap.data()?['subscriptionStatus'];
        if (raw is String && status != 'canceled') {
          final tier = _parse(raw);
          if (tier != SubscriptionTier.none) return tier; // honor active cloud sub
        }
      } catch (_) {
        // Firestore unreachable — fall back to the local value.
      }
    }
    final local = await appSecureStorage.read(key: 'subscription_$_uid');
    return _parse(local);
  }

  /// Dev mock: grants a tier on-device (real billing writes Firestore).
  Future<void> save(SubscriptionTier tier) =>
      appSecureStorage.writeSecure('subscription_$_uid', tier.name);

  SubscriptionTier _parse(Object? name) => SubscriptionTier.values.firstWhere(
        (t) => t.name == name,
        orElse: () => SubscriptionTier.none,
      );
}

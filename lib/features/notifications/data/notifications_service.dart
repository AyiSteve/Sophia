/// Purpose: Registers the device for push notifications so Sophie can tell the
/// user when a captured item has been understood ("Saved: … · filed under Japan
/// Trip · 2 actions"). Requests permission, stores the FCM token under the
/// signed-in user, and keeps it fresh. Sending happens server-side (enrichItem).
/// Responsibilities: request permission; save/refresh the FCM token per user.
/// Dependencies: firebase_messaging, firebase_auth, cloud_firestore.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/google_providers.dart';

final notificationsServiceProvider = Provider<NotificationsService>(
  (ref) => NotificationsService(
    ref.watch(firebaseAuthProvider),
    ref.watch(firebaseFirestoreProvider),
  ),
);

class NotificationsService {
  NotificationsService(this._auth, this._firestore);

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  bool _started = false;

  /// Asks for notification permission (once) and registers the device's FCM
  /// token for the signed-in user. Safe to call on every app start.
  Future<void> registerForPush() async {
    if (_started) return;
    _started = true;
    try {
      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) return;

      final token = await messaging.getToken();
      await _saveToken(token);

      messaging.onTokenRefresh.listen(_saveToken);
    } catch (e) {
      debugPrint('notifications: registration skipped ($e)');
    }
  }

  Future<void> _saveToken(String? token) async {
    final uid = _auth.currentUser?.uid;
    if (token == null || uid == null) return;
    try {
      await _firestore.collection('users').doc(uid).set({
        'fcmTokens': FieldValue.arrayUnion([token]),
      }, SetOptions(merge: true));
    } catch (_) {/* best-effort */}
  }
}

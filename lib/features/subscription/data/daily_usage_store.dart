/// Purpose: Tracks each user's Claude token usage for the current day (resets at
/// local midnight), used to enforce per-tier daily limits.
/// Responsibilities: read today's tokens; add to them. On-device, per-uid.
/// Dependencies: firebase_auth (uid), hardened secure storage, date helper.
library;

import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/datetime/date_formatting.dart';
import '../../../core/providers/google_providers.dart';
import '../../../core/secure/secure_storage.dart';

final dailyUsageStoreProvider = Provider<DailyUsageStore>(
  (ref) => DailyUsageStore(ref.watch(firebaseAuthProvider)),
);

class DailyUsageStore {
  DailyUsageStore(this._auth);

  final FirebaseAuth _auth;

  String get _uid => _auth.currentUser?.uid ?? 'anon';
  String get _today => DateTime.now().ymd;

  /// Tokens used so far today (0 once the day rolls over).
  Future<int> todayTokens() async {
    final raw = await appSecureStorage.read(key: 'daily_usage_$_uid');
    if (raw == null) return 0;
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      if (m['date'] == _today) return (m['tokens'] as num?)?.toInt() ?? 0;
    } catch (_) {}
    return 0; // different day → reset
  }

  /// Adds [tokens] to today's running total.
  Future<void> add(int tokens) async {
    if (tokens <= 0) return;
    final current = await todayTokens();
    await appSecureStorage.writeSecure(
      'daily_usage_$_uid',
      jsonEncode({'date': _today, 'tokens': current + tokens}),
    );
  }
}

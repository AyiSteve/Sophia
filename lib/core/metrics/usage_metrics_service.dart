/// Purpose: Shared, cross-user app metrics backed by Firestore — the user
/// registry (for total registered users) and global Claude token-usage rollups
/// bucketed by day (for day/week/month/year views in developer mode).
/// Responsibilities: upsert the signed-in user; increment per-day global usage
/// counters on each Claude call; read totals over a time window.
/// SECURITY: stores NO user content — only an email/displayName for the registry
/// and aggregate token counts. Writes are best-effort and never throw into the
/// app (Firestore may be disabled in the console during early dev).
/// Dependencies: cloud_firestore, firebase_auth, token-cost helper.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../datetime/date_formatting.dart';
import '../logging/app_logger.dart';
import '../providers/google_providers.dart';
import '../telemetry/token_usage.dart';

final usageMetricsServiceProvider = Provider<UsageMetricsService>(
  (ref) => UsageMetricsService(
    ref.watch(firebaseFirestoreProvider),
    ref.watch(firebaseAuthProvider),
  ),
);

/// Time spans the developer screen can roll usage up over.
enum MetricWindow { day, week, month, year }

extension MetricWindowX on MetricWindow {
  String get label => switch (this) {
        MetricWindow.day => 'Day',
        MetricWindow.week => 'Week',
        MetricWindow.month => 'Month',
        MetricWindow.year => 'Year',
      };

  /// Start of this window (local time), relative to [now].
  DateTime startFrom(DateTime now) {
    final midnight = DateTime(now.year, now.month, now.day);
    return switch (this) {
      MetricWindow.day => midnight,
      MetricWindow.week => midnight.subtract(const Duration(days: 6)),
      MetricWindow.month => midnight.subtract(const Duration(days: 29)),
      MetricWindow.year => midnight.subtract(const Duration(days: 364)),
    };
  }
}

/// Aggregated metrics for one [MetricWindow], plus the all-time user total.
class AppMetrics {
  const AppMetrics({
    required this.totalUsers,
    required this.newUsers,
    required this.requests,
    required this.inputTokens,
    required this.outputTokens,
    required this.costUsd,
  });

  final int totalUsers; // all-time registered users
  final int newUsers; // users registered within the window
  final int requests;
  final int inputTokens;
  final int outputTokens;
  final double costUsd;

  int get totalTokens => inputTokens + outputTokens;

  static const empty = AppMetrics(
    totalUsers: 0,
    newUsers: 0,
    requests: 0,
    inputTokens: 0,
    outputTokens: 0,
    costUsd: 0,
  );
}

class UsageMetricsService {
  UsageMetricsService(this._firestore, this._auth);

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  CollectionReference<Map<String, dynamic>> get _users =>
      _firestore.collection('users');
  CollectionReference<Map<String, dynamic>> get _usage =>
      _firestore.collection('globalUsage');
  DocumentReference<Map<String, dynamic>> get _summary =>
      _firestore.collection('globalStats').doc('summary');

  /// Upsert the signed-in user into the registry. `createdAt` is written once
  /// (on first sight); `lastSeen` updates every launch. The first sighting also
  /// bumps the all-users counters (a readable aggregate, since security rules
  /// forbid clients from listing the whole `users` collection). Best-effort.
  Future<void> registerUser() async {
    final user = _auth.currentUser;
    if (user == null) return;
    try {
      final ref = _users.doc(user.uid);
      final today = _dayKey(DateTime.now());
      await _firestore.runTransaction((tx) async {
        final snap = await tx.get(ref);
        final isNew = !snap.exists;
        final data = <String, dynamic>{
          'email': user.email,
          'displayName': user.displayName,
          'lastSeen': FieldValue.serverTimestamp(),
        };
        if (isNew) data['createdAt'] = FieldValue.serverTimestamp();
        tx.set(ref, data, SetOptions(merge: true));
        if (isNew) {
          // Distributed counters readable by any signed-in user (no PII).
          tx.set(_summary, {'totalUsers': FieldValue.increment(1)},
              SetOptions(merge: true));
          tx.set(_usage.doc(today),
              {'date': today, 'newUsers': FieldValue.increment(1)},
              SetOptions(merge: true));
        }
      });
    } catch (e) {
      AppLogger.info('metrics: registerUser skipped ($e)');
    }
  }

  /// Increment the global usage counters for today's date bucket. Best-effort.
  Future<void> recordUsage({
    required String model,
    required int input,
    required int output,
    required DateTime now,
  }) async {
    if (input == 0 && output == 0) return;
    final cost = tokenCostUsd(model, input, output);
    try {
      await _usage.doc(_dayKey(now)).set({
        'date': _dayKey(now),
        'requests': FieldValue.increment(1),
        'inputTokens': FieldValue.increment(input),
        'outputTokens': FieldValue.increment(output),
        // Stored as integer micro-dollars to avoid float drift across increments.
        'costUsdMicros': FieldValue.increment((cost * 1e6).round()),
      }, SetOptions(merge: true));
    } catch (e) {
      AppLogger.info('metrics: recordUsage skipped ($e)');
    }
  }

  /// Read aggregate metrics for [window], relative to [now]. Reads only the
  /// readable aggregate docs (`globalStats/summary` + `globalUsage` buckets) —
  /// never lists the `users` collection, which rules (correctly) forbid.
  Future<AppMetrics> load(MetricWindow window, DateTime now) async {
    final start = window.startFrom(now);

    final summarySnap = await _summary.get();
    final totalUsers =
        (summarySnap.data()?['totalUsers'] as num?)?.toInt() ?? 0;

    var requests = 0, input = 0, output = 0, costMicros = 0, newUsers = 0;
    final snap =
        await _usage.where('date', isGreaterThanOrEqualTo: _dayKey(start)).get();
    for (final doc in snap.docs) {
      final d = doc.data();
      requests += (d['requests'] as num?)?.toInt() ?? 0;
      input += (d['inputTokens'] as num?)?.toInt() ?? 0;
      output += (d['outputTokens'] as num?)?.toInt() ?? 0;
      costMicros += (d['costUsdMicros'] as num?)?.toInt() ?? 0;
      newUsers += (d['newUsers'] as num?)?.toInt() ?? 0;
    }

    return AppMetrics(
      totalUsers: totalUsers,
      newUsers: newUsers,
      requests: requests,
      inputTokens: input,
      outputTokens: output,
      costUsd: costMicros / 1e6,
    );
  }

  /// YYYY-MM-DD in local time — sortable as a string, so range queries work.
  String _dayKey(DateTime d) => d.ymd;
}

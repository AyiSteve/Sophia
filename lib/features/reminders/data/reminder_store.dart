/// Purpose: On-device persistence for Sophie's scheduled reminders (Keychain,
/// namespaced per user). Tracks two sets: the notification ids scheduled for
/// upcoming calendar events (so re-scans are idempotent and deletions prune),
/// and the AI/user-created reminders (so they can be listed and cancelled).
/// Responsibilities: load/save the id set + the reminder records.
/// Dependencies: firebase_auth (uid namespace), flutter_secure_storage.
library;

import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/secure/secure_storage.dart';

/// A user/AI-created reminder that fires at [whenIso] (local ISO 8601).
class ReminderRecord {
  ReminderRecord({
    required this.id,
    required this.title,
    required this.body,
    required this.whenIso,
  });

  final int id;
  final String title;
  final String body;
  final String whenIso;

  Map<String, dynamic> toJson() =>
      {'id': id, 'title': title, 'body': body, 'when': whenIso};

  factory ReminderRecord.fromJson(Map<String, dynamic> j) => ReminderRecord(
        id: j['id'] as int,
        title: (j['title'] ?? '') as String,
        body: (j['body'] ?? '') as String,
        whenIso: (j['when'] ?? '') as String,
      );
}

class ReminderStore {
  ReminderStore(this._auth);

  final FirebaseAuth _auth;
  static const _storage = appSecureStorage;

  String? get _uid => _auth.currentUser?.uid;

  Future<Set<int>> calendarIds() async {
    final uid = _uid;
    if (uid == null) return {};
    final raw = await _storage.read(key: 'reminders_cal_$uid');
    if (raw == null) return {};
    try {
      return {for (final e in jsonDecode(raw) as List) e as int};
    } catch (_) {
      return {};
    }
  }

  Future<void> setCalendarIds(Set<int> ids) async {
    final uid = _uid;
    if (uid == null) return;
    await _storage.writeSecure('reminders_cal_$uid', jsonEncode(ids.toList()));
  }

  Future<List<ReminderRecord>> aiReminders() async {
    final uid = _uid;
    if (uid == null) return [];
    final raw = await _storage.read(key: 'reminders_ai_$uid');
    if (raw == null) return [];
    try {
      return [
        for (final e in jsonDecode(raw) as List)
          ReminderRecord.fromJson((e as Map).cast<String, dynamic>()),
      ];
    } catch (_) {
      return [];
    }
  }

  Future<void> setAiReminders(List<ReminderRecord> list) async {
    final uid = _uid;
    if (uid == null) return;
    await _storage.writeSecure(
        'reminders_ai_$uid', jsonEncode([for (final r in list) r.toJson()]));
  }
}

/// Purpose: Centralized crash/error reporting via Firebase Crashlytics. Wrapped
/// so the rest of the app never imports Crashlytics directly and so calls are
/// safe (no-op) when Crashlytics is unavailable (tests / not yet enabled).
/// Responsibilities: breadcrumb logs, non-fatal error records, anonymized user.
/// SECURITY: pass only metadata — never user content (bodies, doc text,
/// descriptions, tokens, AI prompts/responses).
/// Dependencies: firebase_crashlytics.
library;

import 'package:firebase_crashlytics/firebase_crashlytics.dart';

class CrashReporter {
  CrashReporter._();

  static FirebaseCrashlytics get _c => FirebaseCrashlytics.instance;

  /// Breadcrumb attached to any later crash report.
  static void log(String message) {
    try {
      _c.log(message);
    } catch (_) {/* Crashlytics unavailable */}
  }

  /// Records a non-fatal failure (e.g. a Result Failure) for diagnosis.
  static void recordNonFatal(String operation, {String? code}) {
    try {
      _c.recordError(
        StateError('$operation failed${code == null ? '' : ' ($code)'}'),
        StackTrace.current,
        reason: operation,
        fatal: false,
      );
    } catch (_) {/* Crashlytics unavailable */}
  }

  /// Associates reports with an anonymized (hashed) user id.
  static Future<void> setUserHash(String hash) async {
    try {
      await _c.setUserIdentifier(hash);
    } catch (_) {/* Crashlytics unavailable */}
  }
}

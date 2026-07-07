/// Purpose: Turn the currently signed-in Google account into an authenticated
/// HTTP client that the typed `googleapis` clients (Calendar/Drive/Docs) consume.
/// Responsibilities: Broker an [auth.AuthClient]; never call any specific API.
/// Dependencies: google_sign_in + extension_google_sign_in_as_googleapis_auth.
library;

import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis_auth/googleapis_auth.dart' as auth;

import '../result/failure.dart';
import '../result/result.dart';

/// Provides an authenticated googleapis client for the signed-in user.
///
/// This is the raw-I/O seam (a "gateway") that all Google API gateways build on.
class GoogleApiClient {
  GoogleApiClient(this._googleSignIn);

  final GoogleSignIn _googleSignIn;

  /// Returns an [auth.AuthClient] bound to the signed-in user's access token.
  ///
  /// Firebase Auth persists across app restarts, but the Google Sign-In session
  /// is in-memory — so after a cold start we restore it via [signInSilently]
  /// before building the client. Without this, the user looks signed in
  /// (Firebase) yet Google API calls fail.
  ///
  /// - Output: [Success] with a client; [AuthFailure] if the session can't be
  ///   restored; [PermissionFailure] if the user declines the [scopes].
  /// - Side effects: may silently restore the session and prompt for [scopes].
  ///
  /// Onboarding only authenticates the user — no Google data scopes are asked
  /// for up front. The FIRST time a feature is used, its gateway passes the
  /// scopes it needs here; if they aren't granted yet we prompt for just those
  /// (incremental consent), so users grant Calendar/Gmail/Docs/etc. only when
  /// they actually use them.
  Future<Result<auth.AuthClient>> authenticatedClient(
      [List<String> scopes = const []]) async {
    try {
      if (_googleSignIn.currentUser == null) {
        await _googleSignIn.signInSilently();
      }
      if (_googleSignIn.currentUser == null) {
        return const Err(AuthFailure('Please sign in again.'));
      }

      // Incremental consent: request only this feature's scopes, only if not
      // already granted.
      if (scopes.isNotEmpty) {
        var granted = false;
        try {
          granted = await _googleSignIn.canAccessScopes(scopes);
        } catch (_) {/* unsupported on some platforms — fall through */}
        if (!granted) {
          granted = await _googleSignIn.requestScopes(scopes);
        }
        if (!granted) {
          return const Err(PermissionFailure(
              'Sophie needs your permission to use this Google feature.'));
        }
      }

      final client = await _googleSignIn.authenticatedClient();
      if (client == null) {
        return const Err(
            AuthFailure('Google session expired. Please sign in again.'));
      }
      return Success(client);
    } catch (e) {
      return Err(UnknownFailure('Failed to build Google client: $e'));
    }
  }
}

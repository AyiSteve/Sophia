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
  /// - Output: [Success] with a client, or [Err] if the Google session can't be
  ///   restored ([AuthFailure]) or token retrieval fails ([UnknownFailure]).
  /// - Side effects: may silently re-establish/refresh the Google session.
  Future<Result<auth.AuthClient>> authenticatedClient() async {
    try {
      if (_googleSignIn.currentUser == null) {
        await _googleSignIn.signInSilently();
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

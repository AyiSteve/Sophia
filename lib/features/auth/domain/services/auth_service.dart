/// Purpose: AI-callable authentication façade. The UI and (later) the AI layer
/// call these methods; the implementation lives in the data layer.
/// Responsibilities: Define the auth action surface — nothing else.
/// Dependencies: domain entity + core Result. No Firebase/Google types here.
library;

import '../../../../core/result/result.dart';
import '../entities/sophie_user.dart';

abstract interface class AuthService {
  /// Emits the current [SophieUser] (or null when signed out) on every change.
  Stream<SophieUser?> authStateChanges();

  /// The currently signed-in user, or null. Synchronous snapshot.
  SophieUser? get currentUser;

  /// Sign in with Google and federate into Firebase Auth.
  ///
  /// - Output: [Success] with the [SophieUser], or a typed [Err]
  ///   (CancelledFailure if the user dismisses the picker, AuthFailure otherwise).
  /// - Side effects: opens the Google account picker; establishes a session.
  Future<Result<SophieUser>> signInWithGoogle();

  /// Sign out of both Google and Firebase.
  ///
  /// - Side effects: clears the local session and cached Google tokens.
  Future<Result<void>> signOut();
}

/// Purpose: Concrete [AuthService] backed by Google Sign-In + Firebase Auth.
/// Responsibilities: Drive the Google→Firebase credential exchange and map
/// Firebase's `User` to the app's [SophieUser]. Translate exceptions to [Failure].
/// Dependencies: firebase_auth, google_sign_in (injected for testability).
library;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../../core/result/failure.dart';
import '../../../../core/result/result.dart';
import '../../../core/google/google_scopes.dart';
import '../domain/entities/sophie_user.dart';
import '../domain/services/auth_service.dart';

class AuthServiceImpl implements AuthService {
  AuthServiceImpl({
    required FirebaseAuth firebaseAuth,
    required GoogleSignIn googleSignIn,
  })  : _firebaseAuth = firebaseAuth,
        _googleSignIn = googleSignIn;

  final FirebaseAuth _firebaseAuth;
  final GoogleSignIn _googleSignIn;

  @override
  Stream<SophieUser?> authStateChanges() =>
      _firebaseAuth.authStateChanges().map(_mapUser);

  @override
  SophieUser? get currentUser => _mapUser(_firebaseAuth.currentUser);

  @override
  Future<Result<SophieUser>> signInWithGoogle() async {
    try {
      final googleUser = await _googleSignIn.signIn();
      if (googleUser == null) {
        return const Err(CancelledFailure('Google sign-in was cancelled.'));
      }

      final googleAuth = await googleUser.authentication;
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      final userCredential =
          await _firebaseAuth.signInWithCredential(credential);
      final user = _mapUser(userCredential.user);
      if (user == null) {
        return const Err(AuthFailure('Sign-in succeeded but no user returned.'));
      }

      // Incremental consent: prompt for any configured scopes the user hasn't
      // granted yet (e.g. newly added Drive access). signOut() does not revoke
      // the prior grant, so without this a returning user keeps the old scopes.
      try {
        await _googleSignIn.requestScopes(GoogleScopes.all);
      } catch (_) {/* user may decline; proceed with whatever was granted */}

      return Success(user);
    } on FirebaseAuthException catch (e) {
      return Err(AuthFailure(e.message ?? 'Firebase auth error.', code: e.code));
    } catch (e) {
      return Err(UnknownFailure('Unexpected sign-in error: $e'));
    }
  }

  @override
  Future<Result<void>> signOut() async {
    try {
      await _googleSignIn.signOut();
      await _firebaseAuth.signOut();
      return const Success(null);
    } catch (e) {
      return Err(UnknownFailure('Sign-out failed: $e'));
    }
  }

  SophieUser? _mapUser(User? user) {
    if (user == null) return null;
    return SophieUser(
      uid: user.uid,
      email: user.email,
      displayName: user.displayName,
      photoUrl: user.photoURL,
    );
  }
}

/// Purpose: App-level identity model, decoupled from FirebaseAuth's `User`.
/// Responsibilities: Hold the minimal user identity Sophie needs.
/// Dependencies: none (pure Dart).
library;

class SophieUser {
  const SophieUser({
    required this.uid,
    this.email,
    this.displayName,
    this.photoUrl,
  });

  final String uid;
  final String? email;
  final String? displayName;
  final String? photoUrl;
}

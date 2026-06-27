/// Purpose: Dependency-injection wiring for the shared Google/Firebase singletons.
/// Responsibilities: Construct FirebaseAuth, GoogleSignIn (with scopes), and the
/// GoogleApiClient so features receive them via Riverpod instead of `new`-ing them.
/// Dependencies: flutter_riverpod, firebase_auth, google_sign_in.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../datetime/device_timezone.dart';
import '../google/google_api_client.dart';
import '../google/google_scopes.dart';

/// The FirebaseAuth singleton.
final firebaseAuthProvider = Provider<FirebaseAuth>(
  (ref) => FirebaseAuth.instance,
);

/// The Cloud Firestore singleton (shared metrics: user registry, usage rollups).
final firebaseFirestoreProvider = Provider<FirebaseFirestore>(
  (ref) => FirebaseFirestore.instance,
);

/// A single GoogleSignIn configured with Sophie's OAuth scopes. Shared so the
/// session used for sign-in is the same one used for API calls.
final googleSignInProvider = Provider<GoogleSignIn>(
  (ref) => GoogleSignIn(scopes: GoogleScopes.all),
);

/// Brokers authenticated googleapis clients for all Google gateways.
final googleApiClientProvider = Provider<GoogleApiClient>(
  (ref) => GoogleApiClient(ref.watch(googleSignInProvider)),
);

/// Resolves the device's IANA timezone (cached). Used when writing events.
final deviceTimezoneProvider = Provider<DeviceTimezone>(
  (ref) => DeviceTimezone(),
);

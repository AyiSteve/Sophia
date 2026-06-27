/// Purpose: Gathers app/auth/token info for the developer screen.
/// Responsibilities: Read package info, platform, environment, Firebase + Google
/// auth status and ID-token expiry. Metadata only — no tokens or content.
/// Dependencies: flutter_riverpod, package_info_plus, firebase_auth,
/// google_sign_in, foundation/io.
library;

import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../core/google/google_scopes.dart';
import '../../../core/providers/google_providers.dart';

final developerInfoServiceProvider =
    Provider<DeveloperInfoService>((ref) => DeveloperInfoService(ref));

class AppInfo {
  const AppInfo({
    required this.version,
    required this.build,
    required this.platform,
    required this.environment,
  });
  final String version;
  final String build;
  final String platform;
  final String environment;
}

class AuthInfo {
  const AuthInfo({
    required this.firebaseSignedIn,
    required this.email,
    required this.googleConnected,
    required this.grantedScopeCount,
    required this.requestedScopeCount,
    this.tokenExpiry,
  });
  final bool firebaseSignedIn;
  final String? email;
  final bool googleConnected;
  final int grantedScopeCount;
  final int requestedScopeCount;
  final DateTime? tokenExpiry;
}

class DeveloperInfoService {
  DeveloperInfoService(this._ref);

  final Ref _ref;

  Future<AppInfo> appInfo() async {
    final info = await PackageInfo.fromPlatform();
    return AppInfo(
      version: info.version,
      build: info.buildNumber,
      platform: Platform.operatingSystem,
      environment: kReleaseMode
          ? 'Production'
          : (kProfileMode ? 'Profile' : 'Development'),
    );
  }

  Future<AuthInfo> authInfo() async {
    final user = _ref.read(firebaseAuthProvider).currentUser;
    final googleUser = _ref.read(googleSignInProvider).currentUser;

    DateTime? expiry;
    if (user != null) {
      try {
        final tokenResult = await user.getIdTokenResult();
        expiry = tokenResult.expirationTime;
      } catch (_) {/* offline / transient */}
    }

    return AuthInfo(
      firebaseSignedIn: user != null,
      email: user?.email ?? googleUser?.email,
      googleConnected: googleUser != null,
      grantedScopeCount: googleUser == null ? 0 : GoogleScopes.all.length,
      requestedScopeCount: GoogleScopes.all.length,
      tokenExpiry: expiry,
    );
  }
}

/// Purpose: Calls the backend `createCheckoutSession` Cloud Function to start a
/// Stripe credit-card checkout for the signed-in user, returning the hosted
/// checkout URL to open in the browser.
/// Responsibilities: POST the tier + Firebase ID token; return the URL.
/// Dependencies: http, firebase_auth, Secrets.
library;

import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../core/config/secrets.dart';
import '../../../core/providers/google_providers.dart';
import '../../../core/result/failure.dart';
import '../../../core/result/result.dart';
import '../domain/subscription.dart';

final stripeCheckoutProvider = Provider<StripeCheckout>(
  (ref) => StripeCheckout(ref.watch(firebaseAuthProvider)),
);

class StripeCheckout {
  StripeCheckout(this._auth);

  final FirebaseAuth _auth;

  /// Whether real card checkout is available (backend deployed + flag set).
  bool get isAvailable => Secrets.stripeConfigured;

  /// Returns the hosted Stripe Checkout URL for [tier].
  Future<Result<String>> checkoutUrl(SubscriptionTier tier) async {
    if (!isAvailable) {
      return const Err(
          UnknownFailure('Card checkout is not configured yet.', code: 'not_configured'));
    }
    final user = _auth.currentUser;
    if (user == null) {
      return const Err(AuthFailure('Sign in to subscribe.'));
    }
    try {
      final token = await user.getIdToken();
      final resp = await http.post(
        Uri.parse(Secrets.stripeCheckoutUrl),
        headers: {
          'content-type': 'application/json',
          'authorization': 'Bearer $token',
        },
        body: jsonEncode({'tier': tier.name}),
      );
      if (resp.statusCode != 200) {
        return Err(NetworkFailure('Checkout failed (${resp.statusCode}).'));
      }
      final json = jsonDecode(resp.body) as Map<String, dynamic>;
      final url = json['url'] as String?;
      if (url == null || url.isEmpty) {
        return const Err(UnknownFailure('No checkout URL returned.'));
      }
      return Success(url);
    } catch (e) {
      return Err(NetworkFailure('Checkout error: $e'));
    }
  }
}

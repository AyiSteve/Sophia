/// Purpose: TEMPLATE for [Secrets]. This file IS committed; the real
/// `secrets.dart` is git-ignored so keys never reach GitHub.
///
/// Setup: copy this file to `secrets.dart` in the same folder and fill in your
/// own values:
///
///   cp lib/core/config/secrets.example.dart lib/core/config/secrets.dart
///
/// Responsibilities: document the shape of the config every build needs.
/// Dependencies: none.
///
/// ⚠️ Never put a real key in THIS file — it is tracked by git. Real values go
/// only in the ignored `secrets.dart`. For production, leave [_anthropicLocal]
/// blank and deploy the `claudeProxy` Cloud Function (see SETUP_BACKEND.md).
library;

class Secrets {
  Secrets._();

  // --- Anthropic (Claude) ----------------------------------------------------

  /// Compile-time override: --dart-define=ANTHROPIC_API_KEY=sk-ant-...
  static const String _anthropicFromDefine =
      String.fromEnvironment('ANTHROPIC_API_KEY');

  /// 👇 Anthropic key for local dev. Leave '' to use the backend proxy instead.
  static const String _anthropicLocal = ''; // e.g. 'sk-ant-api03-...'

  /// The Anthropic key to use for direct (dev) calls. Empty → use the backend.
  static String get anthropicApiKey =>
      _anthropicFromDefine.isNotEmpty ? _anthropicFromDefine : _anthropicLocal;

  /// URL of the deployed `claudeProxy` Cloud Function (used when no local
  /// Anthropic key is set). Override: --dart-define=CLAUDE_PROXY_URL=https://...
  static const String claudeProxyUrl = String.fromEnvironment(
    'CLAUDE_PROXY_URL',
    defaultValue: 'https://us-central1-YOUR_PROJECT.cloudfunctions.net/claudeProxy',
  );

  // --- Google ---------------------------------------------------------------
  // NOTE: Google auth/config is read NATIVELY from ios/Runner/GoogleService-Info.plist
  // (google_sign_in + Firebase use the plist, not these constants). These are
  // kept here only so every key is visible in one spot — to actually change
  // them, edit the plist, not this file.

  static const String googleApiKey = 'YOUR_GOOGLE_API_KEY';
  static const String googleClientId = 'YOUR_CLIENT_ID.apps.googleusercontent.com';
}

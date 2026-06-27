/// Purpose: Client for Sophie's Claude proxy (a Cloud Function holding Sophie's
/// own Anthropic key). The app sends the signed-in user's Firebase ID token;
/// the backend authenticates it and forwards to the Claude Messages API. End
/// users never supply an API key.
/// Responsibilities: POST one request to the proxy and parse the response.
/// Dependencies: http, firebase_auth, core Result + AppConfig.
library;

import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import '../../../core/config/secrets.dart';
import '../../../core/result/failure.dart';
import '../../../core/result/result.dart';

/// Parsed Claude response: raw content blocks, stop reason, model, and token
/// usage (for cost monitoring).
class AnthropicResponse {
  const AnthropicResponse({
    required this.content,
    required this.stopReason,
    required this.model,
    required this.inputTokens,
    required this.outputTokens,
  });

  final List<dynamic> content;
  final String stopReason;
  final String model;
  final int inputTokens;
  final int outputTokens;
}

class AnthropicClient {
  AnthropicClient(this._firebaseAuth,
      {this.model = 'claude-opus-4-8', this.maxTokens = 4096});

  final FirebaseAuth _firebaseAuth;
  final String model;
  final int maxTokens;

  /// Sends one request. Uses a local Anthropic key (direct call) when one is set
  /// in [Secrets] — for local dev — otherwise routes through Sophie's backend
  /// proxy using the signed-in user's Firebase token.
  ///
  /// [model]/[maxTokens] override the defaults for this call (e.g. a cheaper
  /// model for background triage).
  Future<Result<AnthropicResponse>> createMessage({
    required String system,
    required List<Map<String, dynamic>> messages,
    required List<Map<String, dynamic>> tools,
    String? model,
    int? maxTokens,
  }) async {
    final body = jsonEncode({
      'model': model ?? this.model,
      'max_tokens': maxTokens ?? this.maxTokens,
      'system': system,
      'messages': messages,
      if (tools.isNotEmpty) 'tools': tools,
    });

    final localKey = Secrets.anthropicApiKey;
    final useDirect = localKey.isNotEmpty;

    final Uri url;
    final Map<String, String> headers;
    if (useDirect) {
      url = Uri.parse('https://api.anthropic.com/v1/messages');
      headers = {
        'content-type': 'application/json',
        'x-api-key': localKey,
        'anthropic-version': '2023-06-01',
      };
    } else {
      final user = _firebaseAuth.currentUser;
      if (user == null) {
        return const Err(AuthFailure('Sign in to use the assistant.'));
      }
      final token = await user.getIdToken();
      url = Uri.parse(Secrets.claudeProxyUrl);
      headers = {
        'content-type': 'application/json',
        'authorization': 'Bearer $token',
      };
    }

    try {
      final response = await http.post(url, headers: headers, body: body);

      if (response.statusCode != 200) {
        final message = _extractError(response.body);
        if (response.statusCode == 401) {
          return Err(AuthFailure('Not authorized: $message', code: '401'));
        }
        return Err(NetworkFailure(
            'Assistant error ${response.statusCode}: $message'));
      }

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final usage = json['usage'];
      return Success(AnthropicResponse(
        content: (json['content'] as List?) ?? const [],
        stopReason: json['stop_reason'] as String? ?? 'end_turn',
        model: json['model'] as String? ?? this.model,
        inputTokens: usage is Map ? (usage['input_tokens'] as int? ?? 0) : 0,
        outputTokens: usage is Map ? (usage['output_tokens'] as int? ?? 0) : 0,
      ));
    } catch (e) {
      return Err(NetworkFailure('Assistant request failed: $e'));
    }
  }

  String _extractError(String body) {
    try {
      final json = jsonDecode(body) as Map<String, dynamic>;
      final error = json['error'];
      if (error is Map && error['message'] is String) {
        return error['message'] as String;
      }
    } catch (_) {/* fall through */}
    return body.isEmpty ? 'Unknown error' : body;
  }
}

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
/// usage (for cost monitoring). [cacheReadTokens]/[cacheWriteTokens] report
/// prompt-cache activity (reads are billed at ~0.1×, writes at ~1.25×).
class AnthropicResponse {
  const AnthropicResponse({
    required this.content,
    required this.stopReason,
    required this.model,
    required this.inputTokens,
    required this.outputTokens,
    this.cacheReadTokens = 0,
    this.cacheWriteTokens = 0,
  });

  final List<dynamic> content;
  final String stopReason;
  final String model;
  final int inputTokens;
  final int outputTokens;
  final int cacheReadTokens;
  final int cacheWriteTokens;
}

class AnthropicClient {
  // Default for interactive/reasoning paths (chat, plan generation, shared-link
  // processing). Sonnet 5 is strong at tool use + planning at ~40% of Opus 4.8's
  // price ($3/$15 vs $5/$25 per 1M). Background jobs (enrichment, email triage,
  // daily report) override this with Haiku explicitly.
  AnthropicClient(this._firebaseAuth,
      {this.model = 'claude-sonnet-5', this.maxTokens = 4096});

  final FirebaseAuth _firebaseAuth;
  final String model;
  final int maxTokens;

  /// Sends one request through Sophie's backend proxy. The app NEVER holds the
  /// Anthropic key — it authenticates with the signed-in user's Firebase ID
  /// token, and the proxy adds the key server-side.
  ///
  /// [model]/[maxTokens] override the defaults for this call (e.g. a cheaper
  /// model for background triage).
  ///
  /// COST: pass [systemBlocks] (a list of `{type:text,...}` blocks, one of them
  /// carrying `cache_control`) instead of [system] to cache a large static
  /// system prefix, and set [cacheTools] to cache the tool schemas. In a
  /// multi-round tool loop these blocks are otherwise re-billed every round;
  /// caching drops repeats to ~10% price.
  Future<Result<AnthropicResponse>> createMessage({
    String? system,
    List<Map<String, dynamic>>? systemBlocks,
    required List<Map<String, dynamic>> messages,
    required List<Map<String, dynamic>> tools,
    String? model,
    int? maxTokens,
    bool cacheTools = false,
  }) async {
    // Add a cache breakpoint to the last tool so the whole tool array is cached.
    var toolsField = tools;
    if (cacheTools && tools.isNotEmpty) {
      toolsField = [...tools];
      final last = Map<String, dynamic>.from(toolsField.last)
        ..['cache_control'] = {'type': 'ephemeral'};
      toolsField[toolsField.length - 1] = last;
    }
    final body = jsonEncode({
      'model': model ?? this.model,
      'max_tokens': maxTokens ?? this.maxTokens,
      if (systemBlocks != null) 'system': systemBlocks
      else if (system != null) 'system': system,
      'messages': messages,
      if (toolsField.isNotEmpty) 'tools': toolsField,
    });

    final user = _firebaseAuth.currentUser;
    if (user == null) {
      return const Err(AuthFailure('Sign in to use the assistant.'));
    }
    final token = await user.getIdToken();
    final url = Uri.parse(Secrets.claudeProxyUrl);
    final headers = {
      'content-type': 'application/json',
      'authorization': 'Bearer $token',
    };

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
        cacheReadTokens: usage is Map
            ? (usage['cache_read_input_tokens'] as int? ?? 0)
            : 0,
        cacheWriteTokens: usage is Map
            ? (usage['cache_creation_input_tokens'] as int? ?? 0)
            : 0,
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

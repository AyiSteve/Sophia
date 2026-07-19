/// Purpose: Turns a life commitment into a living plan. Sophie (Claude)
/// decomposes the commitment + why + target date into an ordered, dependency-
/// aware set of steps. This is the engine ChatGPT lacks: not an answer, but a
/// structured plan the app then carries forward to completion.
/// Responsibilities: gate + bill the call, prompt Claude for structured steps,
/// parse defensively (resolving dependency indices to step ids), record usage.
/// Dependencies: flutter_riverpod, AnthropicClient, usage gate + metrics.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/datetime/date_formatting.dart';
import '../../../core/metrics/usage_metrics_service.dart';
import '../../../core/result/failure.dart';
import '../../../core/result/result.dart';
import '../../../core/telemetry/token_usage.dart';
import '../../ai/data/assistant_orchestrator.dart';
import '../../subscription/data/usage_gate.dart';
import '../domain/entities/active_plan.dart';

final planPlannerProvider = Provider<PlanPlanner>((ref) => PlanPlanner(ref));

class PlanPlanner {
  PlanPlanner(this._ref);

  final Ref _ref;

  /// Generates ordered, dependency-aware steps for [plan]. Returns the steps
  /// (with fresh ids and resolved dependencies) ready to store on the plan.
  Future<Result<List<PlanStep>>> plan(ActivePlan plan) async {
    switch (await _ref.read(usageGateProvider).check()) {
      case UsageBlock.notSubscribed:
        return const Err(
            ValidationFailure('Subscribe to let Sophie plan this.'));
      case UsageBlock.dailyLimit:
        return const Err(ValidationFailure(
            "You've reached today's limit. Try again tomorrow or upgrade."));
      case UsageBlock.ok:
        break;
    }

    final now = DateTime.now();
    final input = StringBuffer()..writeln('Commitment: ${plan.title}');
    if (plan.why.trim().isNotEmpty) {
      input.writeln('Why it matters: ${plan.why.trim()}');
    }
    if (plan.targetDate != null) {
      input.writeln('Target date: ${plan.targetDate!.mediumDate}');
    }
    input.writeln('Today is ${now.mediumDate}.');

    const system = '''
You are Sophie, a life agent that turns big commitments into achievable plans and
drives them to completion. Break the user's commitment into a realistic,
ORDERED, DEPENDENCY-AWARE sequence of steps.

Return ONLY a JSON object (no prose, no code fences) with this exact shape:
{
  "steps": [
    {
      "title": "<a concrete step starting with a verb>",
      "dependsOn": [<indexes of earlier steps that must finish first>],
      "dueInDays": <int days from today, or null>
    }
  ]
}
Rules: 6 to 12 steps, ordered from start to done. "dependsOn" holds the ARRAY
INDEXES (0-based, referring to earlier steps in this list) that must be complete
before this step can start — use [] when a step can start immediately. Steps are
concrete actions, not vague ("Book the movers", not "Handle logistics"). Spread
dueInDays sensibly across the timeframe. Output must be valid JSON, nothing else.''';

    final result = await _ref.read(anthropicClientProvider).createMessage(
          system: system,
          messages: [
            {'role': 'user', 'content': input.toString()}
          ],
          tools: const <Map<String, dynamic>>[],
          maxTokens: 1200,
        );

    return result.fold(
      (response) {
        _ref.read(tokenUsageProvider).record(
            model: response.model,
            input: response.inputTokens,
            output: response.outputTokens);
        unawaited(_ref.read(usageMetricsServiceProvider).recordUsage(
              model: response.model,
              input: response.inputTokens,
              output: response.outputTokens,
              now: DateTime.now(),
            ));
        unawaited(_ref
            .read(usageGateProvider)
            .record(response.inputTokens + response.outputTokens));

        final steps = _parse(_firstText(response.content), plan.id);
        if (steps == null || steps.isEmpty) {
          return const Err<List<PlanStep>>(
              UnknownFailure('Sophie could not draft a plan. Please retry.'));
        }
        return Success(steps);
      },
      (failure) => Err(failure),
    );
  }

  /// Parses Claude's JSON into [PlanStep]s, assigning stable ids and resolving
  /// each step's dependency INDEXES to the ids of the steps at those positions.
  List<PlanStep>? _parse(String text, String planId) {
    final start = text.indexOf('{');
    final end = text.lastIndexOf('}');
    if (start < 0 || end <= start) return null;
    Map<String, dynamic> json;
    try {
      json = jsonDecode(text.substring(start, end + 1)) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
    final raw = json['steps'];
    if (raw is! List || raw.isEmpty) return null;

    // Pre-assign ids by index so dependsOn indexes can be resolved to ids.
    final ids = [for (var i = 0; i < raw.length; i++) 's${i}_$planId'];
    final steps = <PlanStep>[];
    for (var i = 0; i < raw.length; i++) {
      final item = raw[i];
      if (item is! Map) continue;
      final title = (item['title'] ?? '').toString().trim();
      if (title.isEmpty) continue;
      final deps = <String>[];
      for (final d in (item['dependsOn'] as List? ?? const [])) {
        final idx = (d as num?)?.toInt();
        if (idx != null && idx >= 0 && idx < ids.length && idx != i) {
          deps.add(ids[idx]);
        }
      }
      final dueInDays = (item['dueInDays'] as num?)?.toInt();
      steps.add(PlanStep(
        id: ids[i],
        title: title,
        dependsOn: deps,
        dueAt: dueInDays == null
            ? null
            : DateTime.now().add(Duration(days: dueInDays)),
      ));
    }
    return steps;
  }

  String _firstText(List<dynamic> content) {
    final b = StringBuffer();
    for (final block in content) {
      if (block is Map && block['type'] == 'text') b.write(block['text']);
    }
    return b.toString().trim();
  }
}

/// Purpose: Turns a life goal into a living plan. Sophie (Claude) decomposes the
/// goal + why + target date into an ordered set of milestones and a few concrete
/// next actions, which the app can materialize as tasks. This is what makes
/// Sophie a life agent: it doesn't just answer — it plans a path to completion.
/// Responsibilities: gate + bill the call, prompt Claude for a structured plan,
/// parse it defensively, record token usage.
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
import '../domain/entities/goal.dart';

final goalPlannerProvider =
    Provider<GoalPlanner>((ref) => GoalPlanner(ref));

/// The structured plan Sophie proposes for a goal.
class GoalPlan {
  const GoalPlan({required this.milestones, required this.nextActions});

  final List<String> milestones;
  final List<PlannedAction> nextActions;
}

class GoalPlanner {
  GoalPlanner(this._ref);

  final Ref _ref;

  Future<Result<GoalPlan>> plan(Goal goal) async {
    // Gate: planning uses the model, so it needs a plan + daily allowance.
    switch (await _ref.read(usageGateProvider).check()) {
      case UsageBlock.notSubscribed:
        return const Err(
            ValidationFailure('Subscribe to let Sophie plan your goals.'));
      case UsageBlock.dailyLimit:
        return const Err(ValidationFailure(
            "You've reached today's token limit. Try again tomorrow or upgrade."));
      case UsageBlock.ok:
        break;
    }

    final now = DateTime.now();
    final input = StringBuffer()
      ..writeln('Goal: ${goal.title}');
    if (goal.why.trim().isNotEmpty) {
      input.writeln('Why it matters: ${goal.why.trim()}');
    }
    if (goal.targetDate != null) {
      input.writeln('Target date: ${goal.targetDate!.mediumDate}');
    }
    input.writeln("Today is ${now.mediumDate}.");

    const system = '''
You are Sophie, a life agent that turns goals into achievable plans and drives
them to completion. Break the user's goal into a realistic path.

Return ONLY a JSON object (no prose, no code fences) with this exact shape:
{
  "milestones": ["<3 to 6 short, ordered milestones from start to done>"],
  "nextActions": [
    {"title": "<a concrete action the user can do now>", "dueInDays": <int days from today>}
  ]
}
Rules: milestones are outcomes, not vague ("Draft business plan", not "Work on
it"). Provide 1 to 3 nextActions — the immediate first steps — each phrased as a
doable task starting with a verb, with a sensible dueInDays (0 = today). Keep the
plan grounded in the goal's timeframe. Output must be valid JSON and nothing else.''';

    final result = await _ref.read(anthropicClientProvider).createMessage(
          system: system,
          messages: [
            {'role': 'user', 'content': input.toString()}
          ],
          tools: const <Map<String, dynamic>>[],
          maxTokens: 900,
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

        final plan = _parse(_firstText(response.content));
        if (plan == null) {
          return const Err<GoalPlan>(
              UnknownFailure('Sophie could not draft a plan. Please retry.'));
        }
        return Success(plan);
      },
      (failure) => Err(failure),
    );
  }

  /// Extracts the JSON object from Claude's text (tolerating stray prose/fences)
  /// and maps it to a [GoalPlan]. Returns null if nothing usable was found.
  GoalPlan? _parse(String text) {
    final start = text.indexOf('{');
    final end = text.lastIndexOf('}');
    if (start < 0 || end <= start) return null;
    Map<String, dynamic> json;
    try {
      json = jsonDecode(text.substring(start, end + 1)) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }

    final milestones = <String>[
      for (final m in (json['milestones'] as List? ?? const []))
        if (m.toString().trim().isNotEmpty) m.toString().trim(),
    ];
    final actions = <PlannedAction>[
      for (final a in (json['nextActions'] as List? ?? const []))
        if (a is Map && (a['title'] ?? '').toString().trim().isNotEmpty)
          PlannedAction(
            title: a['title'].toString().trim(),
            dueInDays: (a['dueInDays'] as num?)?.toInt(),
          ),
    ];
    if (milestones.isEmpty && actions.isEmpty) return null;
    return GoalPlan(milestones: milestones, nextActions: actions);
  }

  String _firstText(List<dynamic> content) {
    final b = StringBuffer();
    for (final block in content) {
      if (block is Map && block['type'] == 'text') b.write(block['text']);
    }
    return b.toString().trim();
  }
}

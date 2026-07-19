/// Purpose: The Understand + Connect engine. Given a captured LifeItem, Sophie
/// reads its content (web_fetch for links, text for notes) and returns a
/// structured enrichment: kind, title, summary, key points, tags, people,
/// locations, the life area it belongs to, which active Plan/Project it relates
/// to, and suggested actions. Generalizes the earlier SharedLinkProcessor.
/// Responsibilities: gate + bill; run the (pause_turn-aware) structured call;
/// merge results back onto the item and persist.
/// Dependencies: flutter_riverpod, AnthropicClient + web tools, plan store (for
/// connection context), LifeItem repository, usage gate + metrics.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/metrics/usage_metrics_service.dart';
import '../../../core/result/failure.dart';
import '../../../core/result/result.dart';
import '../../../core/telemetry/token_usage.dart';
import '../../ai/data/assistant_orchestrator.dart';
import '../../ai/data/web_tools.dart';
import '../../plans/data/plan_store.dart';
import '../../plans/domain/entities/active_plan.dart';
import '../../subscription/data/usage_gate.dart';
import '../domain/life_item.dart';
import 'life_item_repository.dart';

/// The stable set of life areas Sophie files things under.
const List<String> kLifeAreas = [
  'travel', 'career', 'work', 'health', 'fitness', 'family', 'finance',
  'home', 'school', 'food', 'shopping', 'personal',
];

final enrichmentPipelineProvider =
    Provider<EnrichmentPipeline>((ref) => EnrichmentPipeline(ref));

class EnrichmentPipeline {
  EnrichmentPipeline(this._ref);
  final Ref _ref;

  /// Enriches [item] in place (understand + connect + suggest) and saves it.
  /// Safe to call fire-and-forget. No-op if already enriched.
  Future<Result<LifeItem>> enrich(LifeItem item) async {
    if (item.isEnriched || item.status == LifeItemStatus.enriching) {
      return Success(item);
    }
    switch (await _ref.read(usageGateProvider).check()) {
      case UsageBlock.notSubscribed:
      case UsageBlock.dailyLimit:
        return const Err(ValidationFailure('Enrichment is gated.'));
      case UsageBlock.ok:
        break;
    }

    // Mark enriching so the UI can show a spinner.
    final repo = _ref.read(lifeItemRepositoryProvider);
    await repo.save(item.copyWith(
        status: LifeItemStatus.enriching, updatedAt: DateTime.now()));

    final plans = ((await _ref.read(planStoreProvider).list()).valueOrNull ??
            const <ActivePlan>[])
        .where((p) => p.status == PlanStatus.active)
        .toList();

    final parsed = await _analyze(item, plans);
    if (parsed == null) {
      // Leave a graceful fallback so it doesn't get stuck "enriching".
      final fallback = item.copyWith(
          status: LifeItemStatus.needsReview, updatedAt: DateTime.now());
      return _saved(await repo.save(fallback));
    }

    final projectIds = <String>[
      for (final m in (parsed['projectMatches'] as List? ?? const []))
        if (m is Map &&
            (m['confidence'] as num? ?? 0) >= 0.6 &&
            (m['projectId'] ?? '').toString().isNotEmpty)
          m['projectId'].toString(),
    ];

    final enriched = item.copyWith(
      status: LifeItemStatus.enriched,
      kind: _kind(parsed['kind']) ?? item.kind,
      title: (parsed['title'] as String?)?.trim().isNotEmpty == true
          ? (parsed['title'] as String).trim()
          : item.title,
      summary: (parsed['summary'] as String?)?.trim(),
      keyPoints: _strs(parsed['keyPoints']),
      tags: _strs(parsed['tags']),
      people: _strs(parsed['people']),
      locations: _strs(parsed['locations']),
      lifeAreas: _strs(parsed['lifeAreas'])
          .where((a) => kLifeAreas.contains(a))
          .toList(),
      projectIds: projectIds,
      suggestedActions: _actions(parsed['suggestedActions']),
      updatedAt: DateTime.now(),
    );
    return _saved(await repo.save(enriched));
  }

  Future<Result<LifeItem>> _saved(Result<LifeItem> r) async => r;

  /// Enriches still-captured, readable items — a bounded catch-up run for
  /// captures made while the app was closed (e.g. via the Share Extension).
  Future<void> enrichPending({int max = 6}) async {
    final items =
        (await _ref.read(lifeItemRepositoryProvider).list()).valueOrNull ??
            const <LifeItem>[];
    final pending = items
        .where((i) =>
            i.status == LifeItemStatus.captured &&
            ((i.sourceUrl?.isNotEmpty ?? false) ||
                (i.rawContent?.trim().isNotEmpty ?? false)))
        .take(max)
        .toList();
    for (final item in pending) {
      await enrich(item);
    }
  }

  Future<Map<String, dynamic>?> _analyze(
      LifeItem item, List<ActivePlan> plans) async {
    final projectList = plans
        .map((p) => '{"id":"${p.id}","title":${jsonEncode(p.title)}}')
        .join(',');

    final system = '''
You are Sophie's enrichment engine. The user sent an item to save. Read it (use
web_fetch if a URL is given) and return ONLY a JSON object, no prose, with:
{
  "kind": one of ${LifeItemKind.values.map((k) => k.name).join('|')},
  "title": "short title",
  "summary": "2-3 sentence plain summary of what it is / why it matters",
  "keyPoints": ["up to 5 concrete takeaways (only if truly present)"],
  "tags": ["3-6 short lowercase tags"],
  "people": ["names mentioned"],
  "locations": ["places mentioned"],
  "lifeAreas": [subset of ${jsonEncode(kLifeAreas)}],
  "projectMatches": [{"projectId":"<id>","confidence":0..1}],
  "suggestedActions": [
    {"type":"task|event|reminder|doc","label":"imperative label",
     "payload":{"title":"...","dueInDays":<int optional>,"durationMin":<int optional>,"content":"<for doc>"}}
  ]
}
The user's active projects are: [$projectList]. Only include a projectMatch if the
item genuinely relates to that project. Suggest 0-3 actions, only if an action is
clearly useful (a deadline, a to-do, something to schedule, notes worth keeping).
If a page can't be read (e.g. a video needing the app), still give a title/kind
from the link and say so briefly in the summary — do NOT invent facts. Output
valid JSON only.''';

    final content = StringBuffer();
    if (item.sourceUrl != null && item.sourceUrl!.isNotEmpty) {
      content.writeln('URL: ${item.sourceUrl}');
    }
    if (item.rawContent != null && item.rawContent!.trim().isNotEmpty) {
      content.writeln('Content: ${item.rawContent!.trim()}');
    }
    if (content.isEmpty) content.writeln('Title: ${item.title}');

    final messages = <Map<String, dynamic>>[
      {'role': 'user', 'content': content.toString()}
    ];
    // COST CONTROL (mirrors the server enrichItem function): only attach the
    // expensive web_fetch tool when there's a URL to read, cap its page
    // content, and drop web_search — enrichment reads the given link, it
    // doesn't browse. A plain note then needs no tools and a single pass.
    final hasUrl = item.sourceUrl != null && item.sourceUrl!.isNotEmpty;
    final tools = hasUrl
        ? <Map<String, dynamic>>[webFetchTool(maxUses: 1, maxContentTokens: 5000)]
        : const <Map<String, dynamic>>[];
    final maxRounds = hasUrl ? 3 : 1;

    for (var round = 0; round < maxRounds; round++) {
      final result = await _ref.read(anthropicClientProvider).createMessage(
            model: 'claude-haiku-4-5', // Haiku handles enrich at ~1/5 the cost
            system: system,
            messages: messages,
            tools: tools,
            maxTokens: 1000,
          );
      final value = result.valueOrNull;
      if (value == null) return null;
      _recordUsage(value.model, value.inputTokens, value.outputTokens);
      messages.add({'role': 'assistant', 'content': value.content});
      if (value.stopReason == 'pause_turn') continue;
      return _parse(_firstText(value.content));
    }
    return null;
  }

  Map<String, dynamic>? _parse(String text) {
    final start = text.indexOf('{');
    final end = text.lastIndexOf('}');
    if (start < 0 || end <= start) return null;
    try {
      return jsonDecode(text.substring(start, end + 1)) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  List<String> _strs(Object? v) => [
        for (final e in (v as List? ?? const []))
          if (e.toString().trim().isNotEmpty) e.toString().trim(),
      ];

  List<Map<String, dynamic>> _actions(Object? v) => [
        for (final e in (v as List? ?? const []))
          if (e is Map && (e['type'] ?? '').toString().isNotEmpty)
            {
              'type': e['type'].toString(),
              'label': (e['label'] ?? '').toString(),
              'payload': (e['payload'] is Map)
                  ? (e['payload'] as Map).cast<String, dynamic>()
                  : <String, dynamic>{},
              'status': 'suggested',
            },
      ];

  LifeItemKind? _kind(Object? raw) {
    for (final k in LifeItemKind.values) {
      if (k.name == raw) return k;
    }
    return null;
  }

  void _recordUsage(String model, int input, int output) {
    _ref.read(tokenUsageProvider).record(model: model, input: input, output: output);
    unawaited(_ref.read(usageMetricsServiceProvider).recordUsage(
        model: model, input: input, output: output, now: DateTime.now()));
    unawaited(_ref.read(usageGateProvider).record(input + output));
  }

  String _firstText(List<dynamic> content) {
    final b = StringBuffer();
    for (final block in content) {
      if (block is Map && block['type'] == 'text') b.write(block['text']);
    }
    return b.toString().trim();
  }
}

/// Purpose: Turns a shared link into durable knowledge. When the user shares a
/// URL into Sophie, this reads the page (web_fetch), writes a compact summary +
/// key takeaways, and appends it to a single running Google Doc ("Sophie —
/// Saved Links"). Later, Sophie reads that doc to recall and act on it (e.g.
/// analyze a travel guide and turn it into a plan).
/// Responsibilities: gate + bill the call, run the fetch/summarize loop
/// (handling server-tool pause_turn), find-or-create the doc, append the entry.
/// Dependencies: flutter_riverpod, AnthropicClient + web tools, document
/// service/actions, usage gate + metrics.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/datetime/date_formatting.dart';
import '../../../core/metrics/usage_metrics_service.dart';
import '../../../core/result/failure.dart';
import '../../../core/result/result.dart';
import '../../../core/telemetry/token_usage.dart';
import '../../documents/domain/commands/document_commands.dart';
import '../../documents/presentation/document_providers.dart';
import '../../subscription/data/usage_gate.dart';
import 'assistant_orchestrator.dart';
import 'web_tools.dart';

final sharedLinkProcessorProvider =
    Provider<SharedLinkProcessor>((ref) => SharedLinkProcessor(ref));

/// The single running doc that holds every saved-link summary.
const String kSavedLinksDocTitle = 'Sophie — Saved Links';

class SharedLinkProcessor {
  SharedLinkProcessor(this._ref);

  final Ref _ref;

  /// Reads [url], summarizes it, and appends the summary to the Saved Links
  /// doc. Returns the entry's title on success.
  Future<Result<String>> saveAndSummarize(String url) async {
    switch (await _ref.read(usageGateProvider).check()) {
      case UsageBlock.notSubscribed:
        return const Err(
            ValidationFailure('Subscribe to let Sophie summarize links.'));
      case UsageBlock.dailyLimit:
        return const Err(ValidationFailure(
            "You've reached today's limit. Try again tomorrow or upgrade."));
      case UsageBlock.ok:
        break;
    }

    final summary = await _summarize(url);
    final entry = summary.valueOrNull;
    if (entry == null) return Err(summary.failureOrNull!);

    final docId = await _ensureDoc();
    if (docId == null) {
      return const Err(NetworkFailure(
          'Sophie summarized the link but could not save it to your Google Doc '
          '(check Documents access).'));
    }

    final block = '\n\n──────────\n${DateTime.now().mediumDate}\n$entry\nLink: $url\n';
    final appended = await _ref.read(documentActionsProvider).append(docId, block);
    if (appended.failureOrNull != null) {
      return Err(appended.failureOrNull!);
    }
    return Success(_titleOf(entry));
  }

  /// Runs Claude with web_fetch (+ web_search fallback) to read and summarize
  /// the page, looping over any server-tool `pause_turn` rounds.
  Future<Result<String>> _summarize(String url) async {
    const system =
        'You are Sophie. The user shared a link to save to their personal '
        'knowledge notes. Use web_fetch to read the page at the URL, then write '
        'a compact entry that STARTS with "Title:" and has EXACTLY this shape:\n'
        'Title: <a short title for the page>\n'
        'Summary: <2-4 sentence plain summary of what it is and covers>\n'
        'Key points:\n- <3 to 6 concise, useful takeaways>\n'
        'If it is a guide (travel, how-to, recipe), pull out the concrete, '
        'actionable specifics (places, steps, tips) FROM THE PAGE.\n\n'
        'CRITICAL RULES:\n'
        '- Output ONLY the entry. Do NOT narrate your process (no "I\'ll fetch", '
        '"the fetch returned nothing", "let me search"). Begin at "Title:".\n'
        '- If the page cannot be read (e.g. a Douyin/TikTok/Instagram video that '
        'needs the app), do NOT invent or pad with generic facts you did not get '
        'from the page. Write only:\n'
        '  Title: <from the shared link text>\n'
        '  Summary: This is a video/page I could not read directly — open it in '
        'the app to view. (add its topic only if the link text states it)\n'
        'and stop. Never present guessed general information as if it came from '
        'the source.';

    final messages = <Map<String, dynamic>>[
      {
        'role': 'user',
        'content': 'Please read and summarize this link for my notes: $url',
      }
    ];
    final tools = <Map<String, dynamic>>[webFetchTool(), webSearchTool()];

    for (var round = 0; round < 5; round++) {
      final result = await _ref.read(anthropicClientProvider).createMessage(
            system: system,
            messages: messages,
            tools: tools,
            maxTokens: 1500,
          );
      final value = result.valueOrNull;
      if (value == null) return Err(result.failureOrNull!);

      _recordUsage(value.model, value.inputTokens, value.outputTokens);
      messages.add({'role': 'assistant', 'content': value.content});

      if (value.stopReason == 'pause_turn') continue; // server tool needs more
      final text = _cleanEntry(_extractText(value.content));
      if (text.isEmpty) {
        return const Err(UnknownFailure('Sophie could not read that link.'));
      }
      return Success(text);
    }
    return const Err(UnknownFailure('Reading the link took too many steps.'));
  }

  /// Finds the running Saved Links doc (by title) or creates it.
  Future<String?> _ensureDoc() async {
    final docs = (await _ref
                .read(documentServiceProvider)
                .listDocuments(query: kSavedLinksDocTitle))
            .valueOrNull ??
        const [];
    for (final d in docs) {
      if (d.title == kSavedLinksDocTitle) return d.id;
    }
    final created = await _ref.read(documentActionsProvider).create(
          const CreateDocumentCommand(
            title: kSavedLinksDocTitle,
            content: "Sophie's saved links & summaries. Ask me about anything "
                "here and I'll remember it.",
          ),
        );
    return created.valueOrNull?.id;
  }

  void _recordUsage(String model, int input, int output) {
    _ref.read(tokenUsageProvider).record(model: model, input: input, output: output);
    unawaited(_ref.read(usageMetricsServiceProvider).recordUsage(
          model: model, input: input, output: output, now: DateTime.now(),
        ));
    unawaited(_ref.read(usageGateProvider).record(input + output));
  }

  /// Drops any process narration the model emitted before the entry: keeps
  /// everything from the first "Title:" line onward.
  String _cleanEntry(String text) {
    final lines = text.split('\n');
    final i = lines.indexWhere(
        (l) => l.trimLeft().toLowerCase().startsWith('title:'));
    return (i >= 0 ? lines.sublist(i).join('\n') : text).trim();
  }

  String _extractText(List<dynamic> content) {
    final b = StringBuffer();
    for (final block in content) {
      if (block is Map && block['type'] == 'text') b.write(block['text']);
    }
    return b.toString().trim();
  }

  /// Pulls the "Title: ..." line out of the entry for the confirmation toast.
  String _titleOf(String entry) {
    for (final line in entry.split('\n')) {
      final t = line.trim();
      if (t.toLowerCase().startsWith('title:')) {
        return t.substring(6).trim();
      }
    }
    return 'Saved link';
  }
}

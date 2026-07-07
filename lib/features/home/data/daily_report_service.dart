/// Purpose: Generates the Home "Daily Report" — a short, actionable briefing of
/// what's happening today and what needs doing, from the user's calendar and
/// unread primary email. Uses the cheap model (Haiku) to keep it inexpensive.
/// Responsibilities: gather calendar + email (honoring AI-access switches), ask
/// Claude for a concise summary, record token usage.
/// Dependencies: flutter_riverpod, calendar/gmail services, AnthropicClient.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/datetime/date_formatting.dart';
import '../../../core/metrics/usage_metrics_service.dart';
import '../../../core/result/result.dart';
import '../../../core/telemetry/token_usage.dart';
import '../../ai/data/assistant_orchestrator.dart';
import '../../calendar/domain/entities/calendar_event.dart';
import '../../calendar/presentation/calendar_providers.dart';
import '../../gmail/domain/entities/email_message.dart';
import '../../gmail/presentation/gmail_providers.dart';
import '../../privacy/presentation/ai_access_providers.dart';
import '../../subscription/data/usage_gate.dart';

final dailyReportServiceProvider =
    Provider<DailyReportService>((ref) => DailyReportService(ref));

/// The current daily briefing. Cached for the session; invalidate to refresh.
final dailyReportProvider = FutureProvider<String>((ref) async {
  final result = await ref.read(dailyReportServiceProvider).generate();
  return result.fold((text) => text, (failure) => throw failure);
});

class DailyReportService {
  DailyReportService(this._ref);

  final Ref _ref;

  static const String _model = 'claude-haiku-4-5';

  Future<Result<String>> generate() async {
    // Gate: subscription + daily token allowance.
    switch (await _ref.read(usageGateProvider).check()) {
      case UsageBlock.notSubscribed:
        return const Success('Subscribe to Pro, Max, or Unlimited to unlock '
            'your daily briefing.');
      case UsageBlock.dailyLimit:
        return const Success("You've reached today's token limit. Your briefing "
            'is back tomorrow, or upgrade your plan.');
      case UsageBlock.ok:
        break;
    }
    final access = await _ref.read(aiAccessStoreProvider).load();
    final now = DateTime.now();

    List<CalendarEvent> events = const [];
    if (access.calendar) {
      final start = DateTime(now.year, now.month, now.day);
      final end = start.add(const Duration(days: 1));
      events = (await _ref.read(calendarServiceProvider).eventsInRange(start, end))
              .valueOrNull ??
          const [];
    }

    List<EmailMessage> emails = const [];
    if (access.gmail) {
      emails = (await _ref.read(gmailServiceProvider).listInbox(
                  query: 'is:unread category:primary', maxResults: 10))
              .valueOrNull ??
          const [];
    }

    if (events.isEmpty && emails.isEmpty) {
      return const Success(
          "You're all clear — nothing on your calendar today and no new "
          'important emails. A good day to get ahead.');
    }

    final input = StringBuffer()
      ..writeln('Today is ${now.mediumDate}.')
      ..writeln('\nCalendar events today:');
    if (events.isEmpty) {
      input.writeln('(none)');
    } else {
      for (final e in events) {
        final when = e.allDay ? 'all day' : 'at ${e.start.hm}';
        final where = (e.location != null && e.location!.isNotEmpty)
            ? ' @ ${e.location}'
            : '';
        input.writeln('- ${e.title} ($when)$where');
      }
    }
    input.writeln('\nUnread primary emails:');
    if (emails.isEmpty) {
      input.writeln('(none)');
    } else {
      for (final m in emails) {
        input.writeln('- From ${m.from}: ${m.subject} — ${m.snippet}');
      }
    }

    const system =
        'You are Sophie, a concise executive assistant. Write a SHORT daily '
        'briefing (3-5 sentences or compact bullet points) summarizing what is '
        'happening today and what the user should do or follow up on, based on '
        "their calendar and unread emails below. Prioritize what's urgent or "
        'time-sensitive. Be specific and actionable. No preamble, no sign-off.';

    final result = await _ref.read(anthropicClientProvider).createMessage(
          system: system,
          messages: [
            {'role': 'user', 'content': input.toString()}
          ],
          tools: const <Map<String, dynamic>>[],
          model: _model,
          maxTokens: 400,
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
        final text = _firstText(response.content);
        return Success(text.isEmpty ? 'No briefing available.' : text);
      },
      (failure) => Err(failure),
    );
  }

  String _firstText(List<dynamic> content) {
    final b = StringBuffer();
    for (final block in content) {
      if (block is Map && block['type'] == 'text') b.write(block['text']);
    }
    return b.toString().trim();
  }
}

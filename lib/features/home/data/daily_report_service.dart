/// Purpose: Generates the Home "My Day" briefing — a short, actionable summary
/// of what's happening today and what needs doing, gathered from the user's
/// calendar, unread primary email, AND open tasks. Uses the cheap model (Haiku)
/// to keep it inexpensive.
/// Responsibilities: gather calendar + email + tasks (honoring AI-access
/// switches) + active plans, ask Claude for a concise summary, record usage.
/// Dependencies: flutter_riverpod, calendar/gmail/task services, AnthropicClient.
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
import '../../plans/data/plan_store.dart';
import '../../plans/domain/entities/active_plan.dart';
import '../../privacy/presentation/ai_access_providers.dart';
import '../../subscription/data/usage_gate.dart';
import '../../tasks/domain/entities/task.dart';
import '../../tasks/presentation/task_providers.dart';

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

  /// How many days ahead the briefing looks so it can warn about what's coming
  /// (deadlines, meetings) a couple of days out — not just today.
  static const int _lookaheadDays = 3;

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

    // Sources Sophie was asked to read but couldn't (permission/scope) — so an
    // empty briefing can explain itself instead of silently saying "all clear".
    final unreadable = <String>[];

    List<CalendarEvent> events = const [];
    if (access.calendar) {
      final start = DateTime(now.year, now.month, now.day);
      // Today plus the next few days, so the briefing can warn ahead.
      final end = start.add(const Duration(days: _lookaheadDays + 1));
      final res =
          await _ref.read(calendarServiceProvider).eventsInRange(start, end);
      events = res.valueOrNull ?? const [];
      if (res.failureOrNull != null) unreadable.add('Calendar');
    }

    List<EmailMessage> emails = const [];
    if (access.gmail) {
      // Recent unread across primary AND updates (deliveries, receipts, bills,
      // travel) — just drop marketing/social noise. `category:primary` alone
      // missed things like Amazon delivery notices (those are "Updates").
      final res = await _ref.read(gmailServiceProvider).listInbox(
          query: 'is:unread newer_than:3d '
              '-category:promotions -category:social -category:forums',
          maxResults: 15);
      emails = res.valueOrNull ?? const [];
      if (res.failureOrNull != null) unreadable.add('Gmail');
    }

    // Open tasks (Google Tasks) — incomplete only, soonest-due first.
    List<Task> tasks = const [];
    if (access.tasks) {
      final res = await _ref.read(taskServiceProvider).listTasks();
      if (res.failureOrNull != null) unreadable.add('Tasks');
      final open = (res.valueOrNull ?? const <Task>[])
          .where((t) => !t.done)
          .toList()
        ..sort((a, b) {
          if (a.dueAt == null && b.dueAt == null) return 0;
          if (a.dueAt == null) return 1; // undated last
          if (b.dueAt == null) return -1;
          return a.dueAt!.compareTo(b.dueAt!);
        });
      tasks = open.take(10).toList();
    }

    // Active plans are internal app data (not a Google service), so they're
    // always available — this is what makes the briefing plan-aware.
    final plans = ((await _ref.read(planStoreProvider).list()).valueOrNull ??
            const <ActivePlan>[])
        .where((p) => p.status == PlanStatus.active)
        .toList();

    if (events.isEmpty && emails.isEmpty && tasks.isEmpty && plans.isEmpty) {
      if (unreadable.isNotEmpty) {
        // Don't pretend it's a quiet day when Sophie simply couldn't read a
        // source — tell the user exactly what to fix.
        return Success(
            "I couldn't read your ${unreadable.join(', ')} right now, so I can't "
            'build a full briefing. Make sure each is connected and enabled in '
            "Profile → Sophie's access (you may need to grant Google permission), "
            'then tap refresh.');
      }
      return const Success(
          "You're all clear — nothing on your calendar today, no new important "
          'emails, and no open tasks. A good day to get ahead — start a plan and '
          'Sophie will help you make progress.');
    }

    final input = StringBuffer()
      ..writeln('Today is ${now.mediumDate}.')
      ..writeln('\nCalendar events (today and the next $_lookaheadDays days):');
    if (events.isEmpty) {
      input.writeln('(none)');
    } else {
      for (final e in events) {
        final day = _dayLabel(e.start, now);
        final when = e.allDay ? 'all day' : 'at ${e.start.hm}';
        final where = (e.location != null && e.location!.isNotEmpty)
            ? ' @ ${e.location}'
            : '';
        input.writeln('- ${e.title} ($day, $when)$where');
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

    input.writeln('\nOpen tasks (incomplete):');
    if (tasks.isEmpty) {
      input.writeln('(none)');
    } else {
      for (final t in tasks) {
        final due =
            t.dueAt != null ? ' (due ${_dayLabel(t.dueAt!, now)})' : '';
        input.writeln('- ${t.title}$due');
      }
    }

    input.writeln('\nActive plans and their next step:');
    if (plans.isEmpty) {
      input.writeln('(none)');
    } else {
      for (final p in plans) {
        final step = p.nextStep?.title;
        final target =
            p.targetDate != null ? ' (by ${p.targetDate!.mediumDate})' : '';
        input.writeln(
            '- ${p.title}$target — next step: ${step ?? 'plan not made yet'}');
      }
    }

    const system =
        'You are Sophie, a life agent — not just an assistant. Write a SHORT '
        'daily briefing covering what is happening and what the user should do, '
        'by pulling the MOST IMPORTANT items from their calendar, unread emails, '
        'and open tasks below. Weigh all three together and surface only what '
        'truly matters — prioritize what is urgent, time-sensitive, or due soon; '
        'ignore noise.\n'
        'Structure it as: first 2-4 bullets for TODAY (what is happening today '
        'and what to do now). THEN a "Heads up:" line (or 1-2 bullets) for '
        'anything important in the NEXT FEW DAYS — an upcoming deadline, meeting, '
        'or task due tomorrow/this week — so the user can prepare ahead; skip '
        'this if nothing notable is coming. THEN, if there are active plans, end '
        'with a "Toward your plans:" line naming the single most important next '
        'step to move a plan forward today. Be specific and actionable. Use the '
        'day labels given (today/tomorrow/weekday). No preamble, no sign-off.\n\n'
        'FORMAT: Each point on its own line starting with "- ". Do NOT prefix '
        'points with a generic label like "Topic:", "Event:", or "Email:". '
        'Instead, lead each point with its own key phrase wrapped in **double '
        'asterisks** to bold it, then the detail — e.g. '
        '"- **Team standup at 9am** — prep the sprint update". Use bold only for '
        "that short lead-in.";

    final result = await _ref.read(anthropicClientProvider).createMessage(
          system: system,
          messages: [
            {'role': 'user', 'content': input.toString()}
          ],
          tools: const <Map<String, dynamic>>[],
          model: _model,
          maxTokens: 550,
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

  /// A short, human day reference relative to [now]: "today", "tomorrow", or a
  /// weekday like "Thu" (with the date for anything further out).
  String _dayLabel(DateTime when, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(when.year, when.month, when.day);
    final diff = day.difference(today).inDays;
    if (diff <= 0) return 'today';
    if (diff == 1) return 'tomorrow';
    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final weekday = names[when.weekday - 1];
    return diff <= 6 ? weekday : '$weekday ${when.mediumDate}';
  }

  String _firstText(List<dynamic> content) {
    final b = StringBuffer();
    for (final block in content) {
      if (block is Map && block['type'] == 'text') b.write(block['text']);
    }
    return b.toString().trim();
  }
}

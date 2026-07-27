/// Purpose: Foreground live monitor. While the app is open (and the moment it
/// returns to the foreground), it watches two things: the primary inbox — Claude
/// triages new/unread mail and important ones fire a local notification + a
/// proactive Sophie chat message — and the calendar — events about to start fire
/// a deterministic (no-AI) reminder. Proactive messages flow through the normal
/// approval-gated assistant.
/// Responsibilities: Polling loop + lifecycle resume, email triage, calendar
/// lead-time reminders, notify, inject chat message.
/// Dependencies: flutter_riverpod, gmail + calendar + chat providers,
/// AnthropicClient, NotificationService.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/metrics/usage_metrics_service.dart';
import '../../../core/notifications/notification_providers.dart';
import '../../../core/telemetry/telemetry_service.dart';
import '../../../core/telemetry/token_usage.dart';
import '../../calendar/presentation/calendar_providers.dart';
import '../../chat/presentation/chat_controller.dart';
import '../../gmail/domain/entities/email_message.dart';
import '../../privacy/presentation/ai_access_providers.dart';
import '../../subscription/data/usage_gate.dart';
import '../../gmail/presentation/gmail_providers.dart';
import 'assistant_orchestrator.dart';

final emailMonitorProvider =
    Provider<EmailMonitor>((ref) => EmailMonitor(ref));

/// Claude's importance verdict for one email.
class EmailTriage {
  EmailTriage({
    required this.important,
    required this.summary,
    required this.suggestion,
  });

  final bool important;
  final String summary;

  /// 'calendar' | 'reply' | 'none'.
  final String suggestion;
}

class EmailMonitor {
  EmailMonitor(this._ref);

  final Ref _ref;
  Timer? _timer;
  AppLifecycleListener? _lifecycle;
  final Set<String> _seen = {};
  final Set<String> _alertedEvents = {};
  bool _seeded = false;
  bool _busy = false;
  bool _calBusy = false;

  static const Duration _interval = Duration(minutes: 2);

  /// Cheap model for background triage (the chat still uses the default Opus).
  static const String _triageModel = 'claude-haiku-4-5';

  /// Most new emails handled per poll (caps a burst's cost).
  static const int _maxPerPoll = 8;

  /// On the first poll after launch, cap how many important unread emails we
  /// surface at once, so opening the app doesn't fire a flood of notifications.
  static const int _maxFirstRunAlerts = 3;

  /// Warn about a calendar event this many minutes before it starts.
  static const int _eventLeadMinutes = 15;

  void start() {
    if (_timer != null) return;
    _ref.read(notificationServiceProvider).init();
    _tick();
    _timer = Timer.periodic(_interval, (_) => _tick());
    // Check the moment the app returns to the foreground — Sophie feels live
    // instead of waiting up to a full poll interval.
    _lifecycle = AppLifecycleListener(onResume: _tick);
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _lifecycle?.dispose();
    _lifecycle = null;
  }

  /// One monitoring pass: email (AI-triaged) and calendar (deterministic).
  Future<void> _tick() async {
    await _checkEmail();
    await _checkCalendar();
  }

  Future<void> _checkEmail() async {
    if (_busy) return;
    // Gate: AI email triage requires a paid plan + daily allowance remaining.
    if (await _ref.read(usageGateProvider).check() != UsageBlock.ok) return;
    // Respect the user's privacy switch: if Sophie's Gmail access is off, don't
    // read the inbox at all.
    final access = await _ref.read(aiAccessStoreProvider).load();
    if (!access.gmail) return;
    _busy = true;
    try {
      // Only unread primary-inbox mail — the cheapest candidate set.
      final result = await _ref
          .read(gmailServiceProvider)
          .listInbox(query: 'is:unread category:primary', maxResults: 10);
      final emails = result.valueOrNull;
      if (emails == null) return; // not authorized / error — stay quiet

      // On the first poll we surface important UNREAD mail too (capped), so
      // opening the app shows Sophie actively flagging things — not silence.
      final firstRun = !_seeded;
      _seeded = true;

      final fresh = emails.where((e) => !_seen.contains(e.id)).toList();
      for (final e in fresh) {
        _seen.add(e.id);
      }

      // Cheap heuristic drop: bounces/daemon mail are never actionable — no
      // Claude call needed.
      final candidates =
          fresh.where((e) => !_isDaemon(e.from)).take(_maxPerPoll).toList();
      if (candidates.isEmpty) return;

      // ONE batched triage call (cheap model) for all new emails.
      final verdicts = await _triageBatch(candidates);
      final maxAlerts = firstRun ? _maxFirstRunAlerts : candidates.length;
      var alerted = 0;
      for (var i = 0; i < candidates.length; i++) {
        final triage = i < verdicts.length ? verdicts[i] : null;
        if (triage != null && triage.important && alerted < maxAlerts) {
          alerted++;
          final email = candidates[i];
          await _ref
              .read(notificationServiceProvider)
              .show('📧 ${_sender(email.from)}', triage.summary);
          _ref.read(telemetryServiceProvider).recordOk('notification.sent');
          _ref
              .read(chatControllerProvider.notifier)
              .injectAssistant(_chatMessage(email, triage));
        }
      }
    } finally {
      _busy = false;
    }
  }

  /// Notifies about calendar events about to start (within [_eventLeadMinutes]).
  /// Deterministic — no AI, so it works for everyone regardless of plan.
  Future<void> _checkCalendar() async {
    if (_calBusy) return;
    final access = await _ref.read(aiAccessStoreProvider).load();
    if (!access.calendar) return;
    _calBusy = true;
    try {
      final now = DateTime.now();
      final result = await _ref
          .read(calendarServiceProvider)
          .eventsInRange(now, now.add(const Duration(hours: 1)));
      final events = result.valueOrNull;
      if (events == null) return;
      for (final e in events) {
        if (e.allDay) continue;
        final mins = e.start.difference(now).inMinutes;
        // Fire once, in the lead window just before the event starts.
        if (mins < 0 || mins > _eventLeadMinutes) continue;
        if (!_alertedEvents.add(e.id)) continue; // already alerted
        final whenStr = mins <= 1 ? 'starting now' : 'in $mins min';
        final loc = (e.location != null && e.location!.isNotEmpty)
            ? ' · ${e.location}'
            : '';
        await _ref
            .read(notificationServiceProvider)
            .show('📅 ${e.title}', 'Starts $whenStr$loc');
        _ref.read(telemetryServiceProvider).recordOk('notification.event');
        _ref.read(chatControllerProvider.notifier).injectAssistant(
              '📅 Heads up: "${e.title}" $whenStr$loc.',
            );
      }
    } finally {
      _calBusy = false;
    }
  }

  /// Triages all [emails] in a single cheap-model call. Returns a verdict per
  /// email in order (nulls where parsing failed).
  Future<List<EmailTriage?>> _triageBatch(List<EmailMessage> emails) async {
    const system =
        'You triage a busy professional\'s unread emails. For EACH email decide '
        'if it is important and time-sensitive enough to interrupt them now. '
        'Reply with ONLY a compact JSON array, no prose, one object per email in '
        'the same order: '
        '[{"important": true|false, "summary": "<=12 words", '
        '"suggestion": "calendar"|"reply"|"none"}]. '
        'Important = needs the user\'s attention or action (meetings, deadlines, '
        'personal or direct messages, urgent requests). Newsletters, promotions, '
        'receipts, and automated notifications are NOT important.';

    final buffer = StringBuffer();
    for (var i = 0; i < emails.length; i++) {
      final e = emails[i];
      buffer.writeln('${i + 1}. From: ${e.from}');
      buffer.writeln('   Subject: ${e.subject}');
      buffer.writeln('   Preview: ${e.snippet}');
    }

    final result = await _ref.read(anthropicClientProvider).createMessage(
          system: system,
          messages: [
            {'role': 'user', 'content': buffer.toString()}
          ],
          tools: const <Map<String, dynamic>>[],
          model: _triageModel,
          maxTokens: 60 * emails.length + 60,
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
        try {
          final text = _firstText(response.content);
          final decoded = jsonDecode(_extractJsonArray(text)) as List<dynamic>;
          return [
            for (final item in decoded)
              item is Map
                  ? EmailTriage(
                      important: item['important'] == true,
                      summary: (item['summary'] ?? '').toString(),
                      suggestion: (item['suggestion'] ?? 'none').toString(),
                    )
                  : null,
          ];
        } catch (_) {
          return <EmailTriage?>[];
        }
      },
      (failure) => <EmailTriage?>[],
    );
  }

  bool _isDaemon(String from) {
    final f = from.toLowerCase();
    return f.contains('mailer-daemon') || f.contains('postmaster@');
  }

  String _chatMessage(EmailMessage email, EmailTriage triage) {
    final base =
        '📧 New email from ${_sender(email.from)} — "${email.subject}". '
        '${triage.summary}';
    switch (triage.suggestion) {
      case 'calendar':
        return '$base Want me to add it to your calendar?';
      case 'reply':
        return '$base Want me to draft a reply?';
      default:
        return base;
    }
  }

  String _firstText(List<dynamic> content) {
    for (final block in content) {
      if (block is Map && block['type'] == 'text') {
        return (block['text'] ?? '').toString();
      }
    }
    return '';
  }

  /// Pulls the first [...] array out of the model's text, tolerant of stray prose.
  String _extractJsonArray(String text) {
    final start = text.indexOf('[');
    final end = text.lastIndexOf(']');
    if (start == -1 || end == -1 || end < start) return text;
    return text.substring(start, end + 1);
  }

  String _sender(String from) {
    final match = RegExp(r'^(.*?)\s*<').firstMatch(from);
    final name = match?.group(1)?.trim();
    return (name == null || name.isEmpty) ? from : name;
  }
}

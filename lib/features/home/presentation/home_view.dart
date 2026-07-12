/// Purpose: The "Home" tab — a focused dashboard: a greeting, the "My Day"
/// briefing (calendar + email + goals, prioritized), and a floating "Type to
/// start" entry into chat. Browsing past chats lives on the Chat tab.
/// Responsibilities: render the daily briefing; route into chat.
/// Dependencies: flutter_riverpod, chat entry helpers, daily report + subs.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/greeting_header.dart';
import '../../../app/sky.dart';
import '../../chat/presentation/open_chat.dart';
import '../../chat/presentation/start_chat_button.dart';
import '../../subscription/domain/subscription.dart';
import '../../subscription/presentation/paywall_screen.dart';
import '../../subscription/presentation/subscription_providers.dart';
import '../data/daily_report_service.dart';

class HomeView extends ConsumerWidget {
  const HomeView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Stack(
      children: [
        // Scrolling dashboard — extra bottom padding so the last content can
        // scroll clear of the floating button.
        ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
          children: const [
            GreetingHeader(),
            _DailyReportCard(),
          ],
        ),
        // Floating "Type to start" — topmost layer, no background block.
        const Align(
          alignment: Alignment.bottomCenter,
          child: StartChatButton(),
        ),
      ],
    );
  }
}

class _DailyReportCard extends ConsumerWidget {
  const _DailyReportCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onHero = heroTextColor(Theme.of(context).brightness);
    final tier =
        ref.watch(subscriptionProvider).valueOrNull ?? SubscriptionTier.none;
    final subscribed = tier.unlocksAi;
    // Only generate (and bill) the report for subscribers.
    final reportAsync = subscribed ? ref.watch(dailyReportProvider) : null;

    return HeroCard(
      onTap: () => openChat(context, ref),
      minHeight: 180,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.wb_sunny, color: onHero),
              const SizedBox(width: 8),
              Text('My Day',
                  style: TextStyle(
                      color: onHero,
                      fontSize: 22,
                      fontWeight: FontWeight.bold)),
              const Spacer(),
              if (subscribed)
                IconButton(
                  tooltip: 'Refresh',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.refresh, color: onHero, size: 20),
                  onPressed: (reportAsync?.isLoading ?? false)
                      ? null
                      : () => ref.invalidate(dailyReportProvider),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (!subscribed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Your AI daily briefing — calendar + email, prioritized.',
                      style: TextStyle(
                          color: onHero.withOpacity(0.95), fontSize: 15)),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: () => openPaywall(context),
                    icon: const Icon(Icons.lock_open),
                    label: const Text('Subscribe to unlock'),
                    style: FilledButton.styleFrom(
                      backgroundColor: onHero,
                      foregroundColor:
                          heroGradient(Theme.of(context).brightness).colors.last,
                    ),
                  ),
                ],
              ),
            )
          else
            reportAsync!.when(
              loading: () => Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Row(
                  children: [
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: onHero),
                    ),
                    const SizedBox(width: 12),
                    Text('Sophie is reviewing your day…',
                        style: TextStyle(color: onHero)),
                  ],
                ),
              ),
              error: (_, __) => Text(
                'Could not build your briefing right now. Tap refresh to retry.',
                style: TextStyle(color: onHero),
              ),
              data: (report) => _ReportText(report: report, color: onHero),
            ),
          const SizedBox(height: 12),
          Text('Tap to chat with Sophie about your day →',
              style: TextStyle(color: onHero.withOpacity(0.85), fontSize: 13)),
        ],
      ),
    );
  }
}

/// Renders the briefing with lightweight markdown: `**bold**` becomes real bold
/// (no literal asterisks) and `-`/`•`/`*` lines render as clean bullets. Bullet
/// lead-ins that Sophie bolds become the bold "header" of each point.
class _ReportText extends StatelessWidget {
  const _ReportText({required this.report, required this.color});

  final String report;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final base = TextStyle(color: color.withOpacity(0.95), fontSize: 15, height: 1.45);
    final lines = report
        .split('\n')
        .map((l) => l.trimRight())
        .where((l) => l.trim().isNotEmpty)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final line in lines) _line(line, base),
      ],
    );
  }

  Widget _line(String line, TextStyle base) {
    final trimmed = line.trimLeft();
    final isBullet = trimmed.startsWith('- ') ||
        trimmed.startsWith('* ') ||
        trimmed.startsWith('• ');
    final content = isBullet ? trimmed.substring(2) : trimmed;

    final text = RichText(
      text: TextSpan(style: base, children: _inlineSpans(content, base)),
    );

    if (!isBullet) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: text,
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('•  ', style: base),
          Expanded(child: text),
        ],
      ),
    );
  }

  /// Splits [text] on `**` markers, toggling bold on each segment so headers
  /// wrapped in `**…**` render bold instead of showing literal asterisks.
  List<TextSpan> _inlineSpans(String text, TextStyle base) {
    final parts = text.split('**');
    return [
      for (var i = 0; i < parts.length; i++)
        if (parts[i].isNotEmpty)
          TextSpan(
            text: parts[i],
            style: i.isOdd
                ? base.copyWith(fontWeight: FontWeight.w700)
                : null,
          ),
    ];
  }
}

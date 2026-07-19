/// Purpose: The "Today" tab — the daily entry point. A short "My Day" briefing
/// plus the single next action across every active plan, so the user opens the
/// app and immediately knows what to do. Plans (not Google apps) are the spine.
/// Responsibilities: render the briefing + cross-plan next steps; route into a
/// plan or into chat.
/// Dependencies: flutter_riverpod, daily report, plan providers, chat entry.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/greeting_header.dart';
import '../../../app/sky.dart';
import '../../chat/presentation/open_chat.dart';
import '../../chat/presentation/start_chat_button.dart';
import '../../lifeitem/domain/life_item.dart';
import '../../lifeitem/presentation/life_item_detail.dart';
import '../../lifeitem/presentation/life_item_providers.dart';
import '../../plans/domain/entities/active_plan.dart';
import '../../plans/presentation/plan_providers.dart';
import '../../plans/presentation/plan_view.dart';
import '../../subscription/domain/subscription.dart';
import '../../subscription/presentation/paywall_screen.dart';
import '../../subscription/presentation/subscription_providers.dart';
import '../data/daily_report_service.dart';

class TodayView extends ConsumerWidget {
  const TodayView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Stack(
      children: [
        ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
          children: const [
            GreetingHeader(),
            _DailyReportCard(),
            SizedBox(height: 20),
            _RecommendedActions(),
            _PlanNextSteps(),
          ],
        ),
        const Align(
          alignment: Alignment.bottomCenter,
          child: StartChatButton(),
        ),
      ],
    );
  }
}

/// Things Sophie recommends acting on, pulled from enriched inbox items.
class _RecommendedActions extends ConsumerWidget {
  const _RecommendedActions();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final items = ref.watch(lifeItemsProvider).valueOrNull ?? const <LifeItem>[];
    final recs = <(LifeItem, String)>[];
    for (final item in items) {
      for (final a in item.suggestedActions) {
        if ((a['status'] ?? 'suggested') == 'suggested') {
          recs.add((item, (a['label'] ?? '').toString()));
          break;
        }
      }
      if (recs.length >= 4) break;
    }
    if (recs.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Recommended by Sophie',
            style: TextStyle(
                fontSize: 16, fontWeight: FontWeight.w700, color: scheme.onSurface)),
        const SizedBox(height: 8),
        for (final (item, label) in recs)
          Card(
            elevation: 0,
            color: scheme.surfaceContainerHighest,
            margin: const EdgeInsets.only(bottom: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: ListTile(
              leading: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [scheme.primary, scheme.secondary]),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.auto_awesome, color: scheme.onPrimary, size: 20),
              ),
              title: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis),
              subtitle: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => openLifeItem(context, item.id),
            ),
          ),
        const SizedBox(height: 20),
      ],
    );
  }
}

/// The one next action from each active plan — the load-reducing core of Today.
class _PlanNextSteps extends ConsumerWidget {
  const _PlanNextSteps();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final plansAsync = ref.watch(plansProvider);

    return plansAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (plans) {
        final active =
            plans.where((p) => p.status == PlanStatus.active).toList();
        if (active.isEmpty) {
          return _emptyPrompt(context, ref, scheme);
        }
        final withNext = [
          for (final p in active)
            if (p.nextStep != null) (p, p.nextStep!),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Your next steps',
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: scheme.onSurface)),
                ),
                TextButton.icon(
                  onPressed: () => newPlan(context, ref),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('New plan'),
                ),
              ],
            ),
            const SizedBox(height: 4),
            if (withNext.isEmpty)
              Text('Every plan is up to date — nothing pending right now.',
                  style: TextStyle(color: scheme.onSurfaceVariant))
            else
              for (final (plan, step) in withNext)
                _NextStepTile(plan: plan, step: step),
          ],
        );
      },
    );
  }

  Widget _emptyPrompt(BuildContext context, WidgetRef ref, ColorScheme scheme) =>
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.map_outlined, color: scheme.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'No active plans yet. Name a commitment and Sophie will '
                    'build the path.',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => newPlan(context, ref),
              icon: const Icon(Icons.add),
              label: const Text('New plan'),
            ),
          ],
        ),
      );
}

class _NextStepTile extends StatelessWidget {
  const _NextStepTile({required this.plan, required this.step});
  final ActivePlan plan;
  final PlanStep step;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ListTile(
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [scheme.primary, scheme.secondary],
            ),
            shape: BoxShape.circle,
          ),
          child: Icon(Icons.arrow_forward, color: scheme.onPrimary, size: 20),
        ),
        title: Text(step.title,
            maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Text(plan.title,
            maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => openPlan(context, plan.id),
      ),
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
                      color: onHero, fontSize: 22, fontWeight: FontWeight.bold)),
              const Spacer(),
              if (subscribed)
                IconButton(
                  tooltip: 'Refresh',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.refresh, color: onHero, size: 20),
                  // Always tappable — a stuck/loading briefing must still be
                  // retryable, otherwise refresh looks broken.
                  onPressed: () => ref.invalidate(dailyReportProvider),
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
/// and `-`/`•`/`*` lines render as clean bullets.
class _ReportText extends StatelessWidget {
  const _ReportText({required this.report, required this.color});

  final String report;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final base =
        TextStyle(color: color.withOpacity(0.95), fontSize: 15, height: 1.45);
    final lines = report
        .split('\n')
        .map((l) => l.trimRight())
        .where((l) => l.trim().isNotEmpty)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [for (final line in lines) _line(line, base)],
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
      return Padding(padding: const EdgeInsets.only(bottom: 6), child: text);
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [Text('•  ', style: base), Expanded(child: text)],
      ),
    );
  }

  List<TextSpan> _inlineSpans(String text, TextStyle base) {
    final parts = text.split('**');
    return [
      for (var i = 0; i < parts.length; i++)
        if (parts[i].isNotEmpty)
          TextSpan(
            text: parts[i],
            style: i.isOdd ? base.copyWith(fontWeight: FontWeight.w700) : null,
          ),
    ];
  }
}

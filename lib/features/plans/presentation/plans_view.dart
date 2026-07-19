/// Purpose: The "Plans" tab — the library of Active Plans. This is a first-class
/// destination; Google services are not. Each plan opens into its own workspace.
/// Responsibilities: list plans with progress, create a new plan, route into the
/// plan view.
/// Dependencies: flutter_riverpod, plan providers, sky theme, date formatting.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/sky.dart';
import '../../../core/datetime/date_formatting.dart';
import '../domain/entities/active_plan.dart';
import 'plan_providers.dart';
import 'plan_view.dart';

class PlansView extends ConsumerWidget {
  const PlansView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plansAsync = ref.watch(plansProvider);

    return plansAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => _ErrorState(onRetry: () => ref.invalidate(plansProvider)),
      data: (plans) {
        final active = plans.where((p) => p.status == PlanStatus.active).toList();
        final done = plans.where((p) => p.status != PlanStatus.active).toList();
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            const _Intro(),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => _newPlan(context, ref),
              icon: const Icon(Icons.add),
              label: const Text('New plan'),
            ),
            const SizedBox(height: 16),
            if (plans.isEmpty)
              const _EmptyState()
            else ...[
              for (final p in active) _PlanCard(plan: p),
              if (done.isNotEmpty) ...[
                const Padding(
                  padding: EdgeInsets.only(top: 8, bottom: 4, left: 4),
                  child: Text('Completed & archived',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                ),
                for (final p in done) _PlanCard(plan: p),
              ],
            ],
          ],
        );
      },
    );
  }

  Future<void> _newPlan(BuildContext context, WidgetRef ref) async {
    final draft = await showDialog<_PlanDraft>(
      context: context,
      builder: (_) => const _PlanDialog(),
    );
    if (draft == null || draft.title.trim().isEmpty) return;
    final result = await ref.read(planActionsProvider).create(
          title: draft.title,
          why: draft.why,
          targetDate: draft.targetDate,
        );
    if (!context.mounted) return;
    final plan = result.valueOrNull;
    if (plan == null) {
      final msg = result.failureOrNull?.message ?? 'Could not create plan.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      return;
    }
    // Straight into the new plan so Sophie can build it.
    openPlan(context, plan.id);
  }
}

class _Intro extends StatelessWidget {
  const _Intro();

  @override
  Widget build(BuildContext context) {
    final onHero = heroTextColor(Theme.of(context).brightness);
    return HeroCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.map_outlined, color: onHero),
              const SizedBox(width: 8),
              Text('Your plans',
                  style: TextStyle(
                      color: onHero, fontSize: 20, fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'The big things you\'re working toward. Sophie turns each into a '
            'living plan and carries it forward.',
            style: TextStyle(color: onHero.withOpacity(0.95)),
          ),
        ],
      ),
    );
  }
}

class _PlanCard extends ConsumerWidget {
  const _PlanCard({required this.plan});
  final ActivePlan plan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final next = plan.nextStep;
    final archived = plan.status != PlanStatus.active;

    return Opacity(
      opacity: archived ? 0.6 : 1,
      child: Card(
        elevation: 0,
        color: scheme.surfaceContainerHighest,
        margin: const EdgeInsets.only(bottom: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => openPlan(context, plan.id),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(plan.title,
                          style: const TextStyle(
                              fontSize: 17, fontWeight: FontWeight.w700)),
                    ),
                    if (plan.status == PlanStatus.completed)
                      Icon(Icons.verified, color: scheme.primary, size: 20),
                    const Icon(Icons.chevron_right),
                  ],
                ),
                if (plan.targetDate != null) ...[
                  const SizedBox(height: 4),
                  Text('Target: ${plan.targetDate!.mediumDate}',
                      style: TextStyle(
                          fontSize: 13, color: scheme.onSurfaceVariant)),
                ],
                const SizedBox(height: 12),
                if (!plan.hasPlan)
                  Text('Tap to have Sophie build the plan →',
                      style: TextStyle(color: scheme.primary, fontSize: 13))
                else ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: plan.progress,
                      minHeight: 8,
                      backgroundColor: scheme.surfaceContainerHigh,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(Icons.arrow_forward, size: 15, color: scheme.tertiary),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          next != null ? next.title : 'All steps done 🎉',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w500),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 40),
      child: Column(
        children: [
          Icon(Icons.map_outlined, size: 48, color: scheme.onSurfaceVariant),
          const SizedBox(height: 12),
          Text('No plans yet',
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurfaceVariant)),
          const SizedBox(height: 6),
          Text('Add your first commitment and let Sophie build the plan.',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Could not load your plans.'),
            const SizedBox(height: 8),
            FilledButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      );
}

/// The value collected by [_PlanDialog].
class _PlanDraft {
  const _PlanDraft(this.title, this.why, this.targetDate);
  final String title;
  final String why;
  final DateTime? targetDate;
}

/// Dialog to capture a new commitment: what it is, why it matters, target date.
class _PlanDialog extends StatefulWidget {
  const _PlanDialog();

  @override
  State<_PlanDialog> createState() => _PlanDialogState();
}

class _PlanDialogState extends State<_PlanDialog> {
  final _title = TextEditingController();
  final _why = TextEditingController();
  DateTime? _target;

  @override
  void dispose() {
    _title.dispose();
    _why.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('New plan'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _title,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Commitment',
                hintText: 'e.g. Move to Salt Lake City',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _why,
              textCapitalization: TextCapitalization.sentences,
              minLines: 2,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Why it matters (optional)',
                hintText: 'What makes this important to you?',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(_target == null
                      ? 'No target date'
                      : 'Target: ${_target!.mediumDate}'),
                ),
                TextButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(Icons.event, size: 18),
                  label: Text(_target == null ? 'Set date' : 'Change'),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
          onPressed: () => Navigator.pop(
              context, _PlanDraft(_title.text, _why.text, _target)),
          child: const Text('Create'),
        ),
      ],
    );
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _target ?? now.add(const Duration(days: 30)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365 * 10)),
    );
    if (picked != null) setState(() => _target = picked);
  }
}

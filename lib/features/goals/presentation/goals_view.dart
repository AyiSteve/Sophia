/// Purpose: The Goals screen — where Sophie stops being a chatbot and becomes a
/// life agent. The user states a goal; Sophie drafts a living plan (milestones +
/// next actions); the user tracks progress and pushes next steps into Tasks.
/// Responsibilities: list goals, add/edit goals, trigger planning, render the
/// plan, toggle milestones, add actions to Tasks, change status/delete.
/// Dependencies: flutter_riverpod, goal providers, date formatting.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/sky.dart';
import '../../../core/datetime/date_formatting.dart';
import '../domain/entities/goal.dart';
import 'goal_providers.dart';

class GoalsView extends ConsumerWidget {
  const GoalsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goalsAsync = ref.watch(goalsProvider);

    return goalsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => _ErrorState(onRetry: () => ref.invalidate(goalsProvider)),
      data: (goals) {
        final active = goals.where((g) => g.status == GoalStatus.active).toList();
        final done = goals.where((g) => g.status != GoalStatus.active).toList();
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            const _Intro(),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => _addGoal(context, ref),
              icon: const Icon(Icons.add),
              label: const Text('New goal'),
            ),
            const SizedBox(height: 16),
            if (goals.isEmpty)
              const _EmptyState()
            else ...[
              for (final g in active) _GoalCard(goal: g),
              if (done.isNotEmpty) ...[
                const Padding(
                  padding: EdgeInsets.only(top: 8, bottom: 4, left: 4),
                  child: Text('Completed & archived',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                ),
                for (final g in done) _GoalCard(goal: g),
              ],
            ],
          ],
        );
      },
    );
  }

  Future<void> _addGoal(BuildContext context, WidgetRef ref) async {
    final draft = await showDialog<_GoalDraft>(
      context: context,
      builder: (_) => const _GoalDialog(),
    );
    if (draft == null || draft.title.trim().isEmpty) return;
    final result = await ref.read(goalActionsProvider).create(
          title: draft.title,
          why: draft.why,
          targetDate: draft.targetDate,
        );
    if (!context.mounted) return;
    final failure = result.failureOrNull;
    if (failure != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(failure.message)));
    }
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
              Icon(Icons.flag, color: onHero),
              const SizedBox(width: 8),
              Text('Goals',
                  style: TextStyle(
                      color: onHero,
                      fontSize: 20,
                      fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Tell Sophie what matters. She turns it into a living plan and helps '
            'you follow through until it\'s done.',
            style: TextStyle(color: onHero.withOpacity(0.95)),
          ),
        ],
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
          Icon(Icons.flag_outlined, size: 48, color: scheme.onSurfaceVariant),
          const SizedBox(height: 12),
          Text('No goals yet',
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurfaceVariant)),
          const SizedBox(height: 6),
          Text('Add your first goal and let Sophie build the plan.',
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
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Could not load your goals.'),
          const SizedBox(height: 8),
          FilledButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

/// A single goal with its living plan. Stateful to track the in-flight planning
/// call and per-card busy state without rebuilding the whole list.
class _GoalCard extends ConsumerStatefulWidget {
  const _GoalCard({required this.goal});
  final Goal goal;

  @override
  ConsumerState<_GoalCard> createState() => _GoalCardState();
}

class _GoalCardState extends ConsumerState<_GoalCard> {
  bool _planning = false;
  bool _busy = false;

  Goal get goal => widget.goal;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final archived = goal.status != GoalStatus.active;

    return Opacity(
      opacity: archived ? 0.6 : 1,
      child: Card(
        elevation: 0,
        color: scheme.surfaceContainerHighest,
        margin: const EdgeInsets.only(bottom: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Title + overflow menu.
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(goal.title,
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w700)),
                  ),
                  _menu(context),
                ],
              ),
              if (goal.why.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(goal.why,
                    style: TextStyle(color: scheme.onSurfaceVariant)),
              ],
              if (goal.targetDate != null) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(Icons.event, size: 15, color: scheme.onSurfaceVariant),
                    const SizedBox(width: 4),
                    Text('Target: ${goal.targetDate!.mediumDate}',
                        style: TextStyle(
                            fontSize: 13, color: scheme.onSurfaceVariant)),
                  ],
                ),
              ],
              const SizedBox(height: 12),

              if (!goal.hasPlan)
                _planCta(context)
              else ...[
                _progressBar(scheme),
                const SizedBox(height: 12),
                ..._milestones(scheme),
                if (goal.nextActions.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('Next steps',
                      style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurface)),
                  const SizedBox(height: 4),
                  ..._nextActions(scheme),
                ],
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _planning ? null : _generatePlan,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Update plan'),
                  ),
                ),
              ],
              if (_planning)
                const Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: Row(
                    children: [
                      SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2)),
                      SizedBox(width: 10),
                      Text('Sophie is drafting your plan…'),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _planCta(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: _planning ? null : _generatePlan,
        icon: const Icon(Icons.auto_awesome),
        label: const Text('Make a plan'),
      ),
    );
  }

  Widget _progressBar(ColorScheme scheme) {
    final done = goal.milestones.where((m) => m.done).length;
    final total = goal.milestones.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: goal.progress,
            minHeight: 8,
            backgroundColor: scheme.surfaceContainerHigh,
          ),
        ),
        const SizedBox(height: 4),
        Text('$done of $total milestones done',
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
      ],
    );
  }

  List<Widget> _milestones(ColorScheme scheme) => [
        for (final m in goal.milestones)
          InkWell(
            onTap: _busy ? null : () => _toggleMilestone(m),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Icon(
                    m.done
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    size: 20,
                    color: m.done ? scheme.primary : scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      m.title,
                      style: TextStyle(
                        decoration: m.done ? TextDecoration.lineThrough : null,
                        color: m.done ? scheme.onSurfaceVariant : scheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ];

  List<Widget> _nextActions(ColorScheme scheme) => [
        for (final a in goal.nextActions)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                Icon(Icons.arrow_right, size: 20, color: scheme.tertiary),
                Expanded(child: Text(a.title)),
                if (a.added)
                  const Padding(
                    padding: EdgeInsets.only(left: 8),
                    child: Row(
                      children: [
                        Icon(Icons.check, size: 16),
                        SizedBox(width: 4),
                        Text('In Tasks', style: TextStyle(fontSize: 12)),
                      ],
                    ),
                  )
                else
                  TextButton(
                    onPressed: _busy ? null : () => _addAction(a),
                    child: const Text('Add to Tasks'),
                  ),
              ],
            ),
          ),
      ];

  Widget _menu(BuildContext context) {
    return PopupMenuButton<String>(
      onSelected: (v) async {
        switch (v) {
          case 'achieved':
            await ref
                .read(goalActionsProvider)
                .setStatus(goal, GoalStatus.achieved);
          case 'active':
            await ref
                .read(goalActionsProvider)
                .setStatus(goal, GoalStatus.active);
          case 'archive':
            await ref
                .read(goalActionsProvider)
                .setStatus(goal, GoalStatus.archived);
          case 'delete':
            await _confirmDelete(context);
        }
      },
      itemBuilder: (_) => [
        if (goal.status != GoalStatus.achieved)
          const PopupMenuItem(value: 'achieved', child: Text('Mark achieved')),
        if (goal.status != GoalStatus.active)
          const PopupMenuItem(value: 'active', child: Text('Move to active')),
        if (goal.status != GoalStatus.archived)
          const PopupMenuItem(value: 'archive', child: Text('Archive')),
        const PopupMenuItem(value: 'delete', child: Text('Delete')),
      ],
    );
  }

  Future<void> _generatePlan() async {
    setState(() => _planning = true);
    final result = await ref.read(goalActionsProvider).plan(goal);
    if (!mounted) return;
    setState(() => _planning = false);
    final failure = result.failureOrNull;
    if (failure != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(failure.message)));
    }
  }

  Future<void> _toggleMilestone(Milestone m) async {
    setState(() => _busy = true);
    await ref.read(goalActionsProvider).setMilestoneDone(goal, m.id, !m.done);
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _addAction(PlannedAction a) async {
    setState(() => _busy = true);
    final result = await ref.read(goalActionsProvider).addActionToTasks(goal, a);
    if (!mounted) return;
    setState(() => _busy = false);
    final failure = result.failureOrNull;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(failure?.message ?? 'Added "${a.title}" to your tasks.'),
    ));
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete goal?'),
        content: Text('"${goal.title}" and its plan will be removed.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true) await ref.read(goalActionsProvider).delete(goal.id);
  }
}

/// The value collected by [_GoalDialog].
class _GoalDraft {
  const _GoalDraft(this.title, this.why, this.targetDate);
  final String title;
  final String why;
  final DateTime? targetDate;
}

/// Dialog to capture a new goal: what it is, why it matters, and an optional
/// target date.
class _GoalDialog extends StatefulWidget {
  const _GoalDialog();

  @override
  State<_GoalDialog> createState() => _GoalDialogState();
}

class _GoalDialogState extends State<_GoalDialog> {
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
      title: const Text('New goal'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _title,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Goal',
                hintText: 'e.g. Launch my side project',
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
              context, _GoalDraft(_title.text, _why.text, _target)),
          child: const Text('Add goal'),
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

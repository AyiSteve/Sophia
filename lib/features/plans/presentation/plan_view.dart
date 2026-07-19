/// Purpose: A single Active Plan's workspace — the hero surface of the product.
/// Shows the ONE next action, what's blocked, and the full step timeline. Google
/// services surface here as contextual actions ON a step (schedule it, make a
/// doc), never as separate destinations.
/// Responsibilities: generate the plan, advance steps, run step-level Google
/// actions, manage plan status.
/// Dependencies: flutter_riverpod, plan providers, chat entry, date formatting.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/datetime/date_formatting.dart';
import '../../../core/result/failure.dart';
import '../../../core/result/result.dart';
import '../../chat/presentation/open_chat.dart';
import '../domain/entities/active_plan.dart';
import 'plan_providers.dart';

/// Opens a plan's workspace by id (re-reads live from [plansProvider]).
void openPlan(BuildContext context, String planId) {
  Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => _PlanScaffold(planId: planId)),
  );
}

/// Prompts for a new commitment, creates the plan, and opens it. Shared entry
/// point so a plan can be started from anywhere (Today, Plans).
Future<void> newPlan(BuildContext context, WidgetRef ref) async {
  final draft = await showDialog<_PlanDraft>(
    context: context,
    builder: (_) => const _NewPlanDialog(),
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
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(result.failureOrNull?.message ?? 'Could not create plan.')));
    return;
  }
  openPlan(context, plan.id);
}

/// The value collected by [_NewPlanDialog].
class _PlanDraft {
  const _PlanDraft(this.title, this.why, this.targetDate);
  final String title;
  final String why;
  final DateTime? targetDate;
}

/// Dialog to capture a new commitment: what it is, why it matters, target date.
class _NewPlanDialog extends StatefulWidget {
  const _NewPlanDialog();

  @override
  State<_NewPlanDialog> createState() => _NewPlanDialogState();
}

class _NewPlanDialogState extends State<_NewPlanDialog> {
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

class _PlanScaffold extends ConsumerWidget {
  const _PlanScaffold({required this.planId});
  final String planId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plans = ref.watch(plansProvider).valueOrNull ?? const <ActivePlan>[];
    final match = plans.where((p) => p.id == planId).toList();
    final plan = match.isEmpty ? null : match.first;
    return Scaffold(
      appBar: AppBar(title: Text(plan?.title ?? 'Plan')),
      body: plan == null
          ? const Center(child: Text('This plan is no longer available.'))
          : PlanView(plan: plan),
    );
  }
}

class PlanView extends ConsumerStatefulWidget {
  const PlanView({super.key, required this.plan});
  final ActivePlan plan;

  @override
  ConsumerState<PlanView> createState() => _PlanViewState();
}

class _PlanViewState extends ConsumerState<PlanView> {
  bool _busy = false;
  bool _generating = false;

  ActivePlan get plan => widget.plan;
  PlanActions get _actions => ref.read(planActionsProvider);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final next = plan.nextStep;
    final blocked = plan.blockedSteps;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        if (plan.why.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(plan.why,
                style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 15)),
          ),
        if (plan.targetDate != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                Icon(Icons.event, size: 16, color: scheme.onSurfaceVariant),
                const SizedBox(width: 6),
                Text('Target: ${plan.targetDate!.mediumDate}',
                    style: TextStyle(color: scheme.onSurfaceVariant)),
              ],
            ),
          ),

        if (!plan.hasPlan)
          _generatePanel(scheme)
        else ...[
          _progress(scheme),
          const SizedBox(height: 16),
          if (next != null) _nextCard(scheme, next),
          if (plan.isComplete)
            _completeBanner(scheme),
          if (blocked.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text('Blocked',
                style: TextStyle(
                    fontWeight: FontWeight.w700, color: scheme.onSurface)),
            const SizedBox(height: 6),
            for (final s in blocked) _stepRow(scheme, s, blocked: true),
          ],
          const SizedBox(height: 20),
          Text('All steps',
              style: TextStyle(
                  fontWeight: FontWeight.w700, color: scheme.onSurface)),
          const SizedBox(height: 6),
          for (final s in plan.steps) _stepRow(scheme, s),
          const SizedBox(height: 20),
          _footer(scheme),
        ],

        if (_generating)
          const Padding(
            padding: EdgeInsets.only(top: 16),
            child: Row(
              children: [
                SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2)),
                SizedBox(width: 12),
                Text('Sophie is building your plan…'),
              ],
            ),
          ),
      ],
    );
  }

  Widget _generatePanel(ColorScheme scheme) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('No steps yet. Let Sophie break this into a plan.',
              style: TextStyle(color: scheme.onSurfaceVariant)),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _generating ? null : _generate,
            icon: const Icon(Icons.auto_awesome),
            label: const Text('Make a plan'),
          ),
        ],
      );

  Widget _progress(ColorScheme scheme) {
    final done = plan.steps.where((s) => s.isDone).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: plan.progress,
            minHeight: 8,
            backgroundColor: scheme.surfaceContainerHigh,
          ),
        ),
        const SizedBox(height: 4),
        Text('$done of ${plan.steps.length} steps done',
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
      ],
    );
  }

  /// The single most important thing to do now, with contextual Google actions.
  Widget _nextCard(ColorScheme scheme, PlanStep step) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.arrow_forward, color: scheme.onPrimaryContainer, size: 18),
              const SizedBox(width: 6),
              Text('Do next',
                  style: TextStyle(
                      color: scheme.onPrimaryContainer,
                      fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 8),
          Text(step.title,
              style: TextStyle(
                  color: scheme.onPrimaryContainer,
                  fontSize: 18,
                  fontWeight: FontWeight.w600)),
          if (step.dueAt != null) ...[
            const SizedBox(height: 4),
            Text('by ${step.dueAt!.mediumDate}',
                style: TextStyle(
                    color: scheme.onPrimaryContainer.withOpacity(0.8),
                    fontSize: 13)),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              FilledButton.icon(
                onPressed: _busy ? null : () => _setDone(step, true),
                icon: const Icon(Icons.check, size: 18),
                label: const Text('Done'),
              ),
              _actionChip(Icons.event, 'Calendar',
                  () => _run(() => _actions.addStepToCalendar(plan, step),
                      'Added to your calendar.')),
              _actionChip(Icons.description, 'Doc',
                  () => _run(() => _actions.createDocForStep(plan, step),
                      'Created a Google Doc for this step.')),
              _actionChip(Icons.chat_bubble_outline, 'Ask Sophie',
                  () => openChat(context, ref)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _actionChip(IconData icon, String label, VoidCallback onTap) =>
      ActionChip(
        avatar: Icon(icon, size: 16),
        label: Text(label),
        onPressed: _busy ? null : onTap,
      );

  Widget _stepRow(ColorScheme scheme, PlanStep step, {bool blocked = false}) {
    final icon = switch (step.status) {
      PlanStepStatus.done => Icons.check_circle,
      PlanStepStatus.blocked => Icons.block,
      PlanStepStatus.todo =>
        blocked ? Icons.lock_clock : Icons.radio_button_unchecked,
    };
    final color = step.isDone
        ? scheme.primary
        : (blocked ? scheme.onSurfaceVariant : scheme.onSurfaceVariant);

    return InkWell(
      onTap: _busy ? null : () => _setDone(step, !step.isDone),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(step.title,
                      style: TextStyle(
                        decoration:
                            step.isDone ? TextDecoration.lineThrough : null,
                        color: step.isDone
                            ? scheme.onSurfaceVariant
                            : scheme.onSurface,
                      )),
                  if (step.dueAt != null || step.calendarEventId != null ||
                      step.docUrl != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Wrap(
                        spacing: 10,
                        children: [
                          if (step.dueAt != null)
                            Text('by ${step.dueAt!.mediumDate}',
                                style: TextStyle(
                                    fontSize: 12,
                                    color: scheme.onSurfaceVariant)),
                          if (step.calendarEventId != null)
                            Text('📅 on calendar',
                                style: TextStyle(
                                    fontSize: 12, color: scheme.onSurfaceVariant)),
                          if (step.docUrl != null)
                            GestureDetector(
                              onTap: () => _open(step.docUrl!),
                              child: Text('📄 open doc',
                                  style: TextStyle(
                                      fontSize: 12, color: scheme.primary)),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            _stepMenu(step),
          ],
        ),
      ),
    );
  }

  Widget _stepMenu(PlanStep step) => PopupMenuButton<String>(
        icon: const Icon(Icons.more_horiz, size: 20),
        onSelected: (v) async {
          switch (v) {
            case 'done':
              await _setDone(step, true);
            case 'todo':
              await _run(
                  () => _actions.setStepStatus(plan, step.id, PlanStepStatus.todo),
                  null);
            case 'block':
              await _run(
                  () => _actions.setStepStatus(
                      plan, step.id, PlanStepStatus.blocked),
                  'Marked blocked.');
            case 'calendar':
              await _run(() => _actions.addStepToCalendar(plan, step),
                  'Added to your calendar.');
            case 'doc':
              await _run(() => _actions.createDocForStep(plan, step),
                  'Created a Google Doc.');
          }
        },
        itemBuilder: (_) => [
          if (!step.isDone)
            const PopupMenuItem(value: 'done', child: Text('Mark done')),
          if (step.isDone)
            const PopupMenuItem(value: 'todo', child: Text('Mark not done')),
          if (step.status != PlanStepStatus.blocked && !step.isDone)
            const PopupMenuItem(value: 'block', child: Text('Mark blocked')),
          if (step.status == PlanStepStatus.blocked)
            const PopupMenuItem(value: 'todo', child: Text('Unblock')),
          const PopupMenuItem(value: 'calendar', child: Text('Add to Calendar')),
          const PopupMenuItem(value: 'doc', child: Text('Create Google Doc')),
        ],
      );

  Widget _completeBanner(ColorScheme scheme) => Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: scheme.tertiaryContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Icon(Icons.celebration, color: scheme.onTertiaryContainer),
              const SizedBox(width: 10),
              Expanded(
                child: Text('Every step is done. Nice work finishing this.',
                    style: TextStyle(color: scheme.onTertiaryContainer)),
              ),
            ],
          ),
        ),
      );

  Widget _footer(ColorScheme scheme) => Wrap(
        spacing: 8,
        children: [
          TextButton.icon(
            onPressed: _generating ? null : _generate,
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text('Rebuild plan'),
          ),
          if (plan.status == PlanStatus.active)
            TextButton.icon(
              onPressed: _busy
                  ? null
                  : () => _run(
                      () => _actions.setStatus(plan, PlanStatus.completed),
                      'Marked complete.'),
              icon: const Icon(Icons.verified, size: 18),
              label: const Text('Complete'),
            ),
          TextButton.icon(
            onPressed: _busy ? null : _confirmDelete,
            icon: Icon(Icons.delete_outline, size: 18, color: scheme.error),
            label: Text('Delete', style: TextStyle(color: scheme.error)),
          ),
        ],
      );

  // — handlers —

  Future<void> _generate() async {
    setState(() => _generating = true);
    final result = await _actions.generatePlan(plan);
    if (!mounted) return;
    setState(() => _generating = false);
    _toastFailure(result.failureOrNull);
  }

  Future<void> _setDone(PlanStep step, bool done) => _run(
      () => _actions.setStepStatus(
          plan, step.id, done ? PlanStepStatus.done : PlanStepStatus.todo),
      null);

  Future<void> _run(
      Future<Result<ActivePlan>> Function() op, String? successMsg) async {
    setState(() => _busy = true);
    final result = await op();
    if (!mounted) return;
    setState(() => _busy = false);
    final failure = result.failureOrNull;
    if (failure != null) {
      _toast(failure.message);
    } else if (successMsg != null) {
      _toast(successMsg);
    }
  }

  Future<void> _open(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null) await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _confirmDelete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete plan?'),
        content: Text('"${plan.title}" and its steps will be removed.'),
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
    if (ok != true) return;
    final result = await _actions.delete(plan.id);
    if (!mounted) return;
    if (result.isSuccess) {
      Navigator.of(context).pop(); // leave the plan view
    } else {
      _toastFailure(result.failureOrNull);
    }
  }

  void _toastFailure(Failure? failure) {
    if (failure != null) _toast(failure.message);
  }

  void _toast(String message) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(message)));
}

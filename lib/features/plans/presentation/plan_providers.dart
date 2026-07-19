/// Purpose: Riverpod wiring for Active Plans — the plan list plus the actions
/// that create plans, ask Sophie to plan them, track step progress, and turn a
/// step into a Google artifact (calendar event / doc). Google services stay as
/// infrastructure the plan drives, never as separate destinations.
/// Responsibilities: expose plansProvider + PlanActions; keep the list fresh.
/// Dependencies: flutter_riverpod, plan store + planner, calendar/doc actions.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/result/result.dart';
import '../../calendar/domain/commands/calendar_commands.dart';
import '../../calendar/presentation/calendar_providers.dart';
import '../../documents/domain/commands/document_commands.dart';
import '../../documents/presentation/document_providers.dart';
import '../data/plan_planner.dart';
import '../data/plan_store.dart';
import '../domain/entities/active_plan.dart';

/// The signed-in user's Active Plans (active first, then completed/archived).
final plansProvider = FutureProvider.autoDispose<List<ActivePlan>>((ref) async {
  final result = await ref.watch(planStoreProvider).list();
  return result.fold((plans) => plans, (failure) => throw failure);
});

final planActionsProvider = Provider<PlanActions>((ref) => PlanActions(ref));

class PlanActions {
  PlanActions(this._ref);
  final Ref _ref;

  PlanStore get _store => _ref.read(planStoreProvider);

  /// Creates a bare plan (no steps yet). Ask Sophie to [generatePlan] next.
  Future<Result<ActivePlan>> create({
    required String title,
    String why = '',
    DateTime? targetDate,
  }) async {
    final now = DateTime.now();
    final plan = ActivePlan(
      id: 'plan_${now.microsecondsSinceEpoch}',
      title: title.trim(),
      why: why.trim(),
      targetDate: targetDate,
      createdAt: now,
      updatedAt: now,
    );
    return _saved(await _store.save(plan));
  }

  /// Asks Sophie to draft (or redraft) the plan's steps, then persists them.
  Future<Result<ActivePlan>> generatePlan(ActivePlan plan) async {
    final result = await _ref.read(planPlannerProvider).plan(plan);
    final steps = result.valueOrNull;
    if (steps == null) return Err(result.failureOrNull!);
    return _saved(
        await _store.save(plan.copyWith(steps: steps, updatedAt: DateTime.now())));
  }

  Future<Result<ActivePlan>> setStepStatus(
      ActivePlan plan, String stepId, PlanStepStatus status) async {
    final updated = plan.copyWith(
      steps: [
        for (final s in plan.steps)
          s.id == stepId ? s.copyWith(status: status) : s,
      ],
      updatedAt: DateTime.now(),
    );
    // Completing the last step completes the whole plan.
    final finished = updated.isComplete && updated.status == PlanStatus.active
        ? updated.copyWith(status: PlanStatus.completed)
        : updated;
    return _saved(await _store.save(finished));
  }

  /// Schedules a step on the user's Google Calendar and links the event to the
  /// step (Google as the plan's "hands").
  Future<Result<ActivePlan>> addStepToCalendar(
      ActivePlan plan, PlanStep step) async {
    final day = step.dueAt ?? DateTime.now();
    final start = DateTime(day.year, day.month, day.day);
    final result = await _ref.read(calendarActionsProvider).add(CreateEventCommand(
          title: step.title,
          start: start,
          end: start.add(const Duration(days: 1)),
          allDay: true,
          description: 'From your Sophie plan: ${plan.title}',
          attendees: const [],
        ));
    final failure = result.failureOrNull;
    if (failure != null) return Err(failure);
    return _updateStep(plan, step.id,
        (s) => s.copyWith(calendarEventId: result.valueOrNull?.id));
  }

  /// Creates a Google Doc for a step and links it (e.g. a checklist or notes).
  Future<Result<ActivePlan>> createDocForStep(
      ActivePlan plan, PlanStep step) async {
    final result = await _ref.read(documentActionsProvider).create(
          CreateDocumentCommand(
            title: '${step.title} — ${plan.title}',
            content: 'Notes for "${step.title}" (part of your plan: '
                '${plan.title}).',
          ),
        );
    final failure = result.failureOrNull;
    if (failure != null) return Err(failure);
    return _updateStep(
        plan, step.id, (s) => s.copyWith(docUrl: result.valueOrNull?.openUrl));
  }

  Future<Result<ActivePlan>> setStatus(
          ActivePlan plan, PlanStatus status) async =>
      _saved(await _store
          .save(plan.copyWith(status: status, updatedAt: DateTime.now())));

  Future<Result<void>> delete(String id) async {
    final result = await _store.delete(id);
    if (result.isSuccess) _ref.invalidate(plansProvider);
    return result;
  }

  // — helpers —

  Future<Result<ActivePlan>> _updateStep(
      ActivePlan plan, String stepId, PlanStep Function(PlanStep) update) async {
    final updated = plan.copyWith(
      steps: [
        for (final s in plan.steps) s.id == stepId ? update(s) : s,
      ],
      updatedAt: DateTime.now(),
    );
    return _saved(await _store.save(updated));
  }

  Future<Result<ActivePlan>> _saved(Result<ActivePlan> result) async {
    if (result.isSuccess) _ref.invalidate(plansProvider);
    return result;
  }
}

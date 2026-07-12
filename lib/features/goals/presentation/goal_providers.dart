/// Purpose: Riverpod wiring for goals — the goal list plus the actions that
/// create goals, ask Sophie to plan them, track progress, and push next actions
/// into the user's tasks (the goal→plan→follow-through loop).
/// Responsibilities: expose goalsProvider + GoalActions; keep the list fresh by
/// invalidating after each mutation.
/// Dependencies: flutter_riverpod, goal store + planner, task actions.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/result/result.dart';
import '../../tasks/domain/commands/task_commands.dart';
import '../../tasks/presentation/task_providers.dart';
import '../data/goal_planner.dart';
import '../data/goal_store.dart';
import '../domain/entities/goal.dart';

/// The signed-in user's goals (active first, then achieved/archived).
final goalsProvider = FutureProvider.autoDispose<List<Goal>>((ref) async {
  final result = await ref.watch(goalStoreProvider).list();
  return result.fold((goals) => goals, (failure) => throw failure);
});

final goalActionsProvider = Provider<GoalActions>((ref) => GoalActions(ref));

class GoalActions {
  GoalActions(this._ref);
  final Ref _ref;

  GoalStore get _store => _ref.read(goalStoreProvider);

  /// Creates a bare goal (no plan yet). Ask Sophie to [plan] it next.
  Future<Result<Goal>> create({
    required String title,
    String why = '',
    DateTime? targetDate,
  }) async {
    final now = DateTime.now();
    final goal = Goal(
      id: 'goal_${now.microsecondsSinceEpoch}',
      title: title.trim(),
      why: why.trim(),
      targetDate: targetDate,
      createdAt: now,
      updatedAt: now,
    );
    final result = await _store.create(goal);
    if (result.isSuccess) _ref.invalidate(goalsProvider);
    return result;
  }

  /// Asks Sophie to draft (or redraft) the living plan for [goal], then persists
  /// the resulting milestones + next actions.
  Future<Result<Goal>> plan(Goal goal) async {
    final result = await _ref.read(goalPlannerProvider).plan(goal);
    return result.fold(
      (p) async {
        final updated = goal.copyWith(
          milestones: [
            for (var i = 0; i < p.milestones.length; i++)
              Milestone(id: 'm${i}_${goal.id}', title: p.milestones[i]),
          ],
          nextActions: p.nextActions,
          updatedAt: DateTime.now(),
        );
        final saved = await _store.save(updated);
        if (saved.isSuccess) _ref.invalidate(goalsProvider);
        return saved;
      },
      (failure) async => Err(failure),
    );
  }

  /// Toggles a milestone's done state and re-persists the goal.
  Future<Result<Goal>> setMilestoneDone(
      Goal goal, String milestoneId, bool done) async {
    final updated = goal.copyWith(
      milestones: [
        for (final m in goal.milestones)
          m.id == milestoneId ? m.copyWith(done: done) : m,
      ],
      updatedAt: DateTime.now(),
    );
    final saved = await _store.save(updated);
    if (saved.isSuccess) _ref.invalidate(goalsProvider);
    return saved;
  }

  /// Pushes a planned action into the user's Google Tasks and marks it added, so
  /// the plan and the task list stay in sync (follow-through).
  Future<Result<Goal>> addActionToTasks(Goal goal, PlannedAction action) async {
    final due = action.dueInDays == null
        ? null
        : DateTime.now().add(Duration(days: action.dueInDays!));
    final created = await _ref.read(taskActionsProvider).create(CreateTaskCommand(
          title: action.title,
          category: 'Goal: ${goal.title}',
          dueAt: due,
        ));
    final failure = created.failureOrNull;
    if (failure != null) return Err(failure);

    final updated = goal.copyWith(
      nextActions: [
        for (final a in goal.nextActions)
          a.title == action.title ? a.copyWith(added: true) : a,
      ],
      updatedAt: DateTime.now(),
    );
    final saved = await _store.save(updated);
    if (saved.isSuccess) _ref.invalidate(goalsProvider);
    return saved;
  }

  Future<Result<Goal>> setStatus(Goal goal, GoalStatus status) async {
    final saved =
        await _store.save(goal.copyWith(status: status, updatedAt: DateTime.now()));
    if (saved.isSuccess) _ref.invalidate(goalsProvider);
    return saved;
  }

  Future<Result<void>> delete(String id) async {
    final result = await _store.delete(id);
    if (result.isSuccess) _ref.invalidate(goalsProvider);
    return result;
  }
}

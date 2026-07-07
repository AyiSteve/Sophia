/// Purpose: Riverpod wiring for tasks.
/// Responsibilities: Service + store providers, the task list, and actions that
/// refresh the list.
/// Dependencies: flutter_riverpod, google_providers (firebaseAuth), tasks data.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/google_providers.dart';
import '../../../core/result/result.dart';
import '../../../core/telemetry/telemetry_service.dart';
import '../data/google_task_service_impl.dart';
import '../data/google_tasks_gateway.dart';
import '../domain/commands/task_commands.dart';
import '../domain/entities/task.dart';
import '../domain/services/task_service.dart';

final _tasksGatewayProvider = Provider<GoogleTasksGateway>(
  (ref) => GoogleTasksGateway(ref.watch(googleApiClientProvider)),
);

/// Tasks are backed by the user's Google Tasks account (synced across devices).
final taskServiceProvider = Provider<TaskService>(
  (ref) => GoogleTaskServiceImpl(ref.watch(_tasksGatewayProvider)),
);

final tasksProvider = FutureProvider.autoDispose<List<Task>>((ref) async {
  final result = await ref.watch(taskServiceProvider).listTasks();
  return result.fold((tasks) => tasks, (failure) => throw failure);
});

final taskActionsProvider = Provider<TaskActions>((ref) => TaskActions(ref));

class TaskActions {
  TaskActions(this._ref);
  final Ref _ref;

  TaskService get _service => _ref.read(taskServiceProvider);
  TelemetryService get _telemetry => _ref.read(telemetryServiceProvider);

  Future<Result<Task>> create(CreateTaskCommand command) async {
    final result =
        await _telemetry.track('task.create', () => _service.createTask(command));
    if (result.isSuccess) _ref.invalidate(tasksProvider);
    return result;
  }

  Future<Result<Task>> update(UpdateTaskCommand command) async {
    final result =
        await _telemetry.track('task.update', () => _service.updateTask(command));
    if (result.isSuccess) _ref.invalidate(tasksProvider);
    return result;
  }

  Future<Result<void>> setDone(String id, bool done) async {
    final result =
        await _telemetry.track('task.setDone', () => _service.setDone(id, done));
    if (result.isSuccess) _ref.invalidate(tasksProvider);
    return result;
  }

  Future<Result<void>> delete(String id) async {
    final result =
        await _telemetry.track('task.delete', () => _service.deleteTask(id));
    if (result.isSuccess) _ref.invalidate(tasksProvider);
    return result;
  }
}

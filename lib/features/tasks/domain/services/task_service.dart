/// Purpose: AI-callable tasks façade. UI and the AI layer call these.
/// Responsibilities: Define the task action surface.
/// Dependencies: domain entity/commands + core Result.
library;

import '../../../../core/result/result.dart';
import '../commands/task_commands.dart';
import '../entities/task.dart';

abstract interface class TaskService {
  /// All tasks, incomplete first then by due date.
  Future<Result<List<Task>>> listTasks();

  Future<Result<Task>> createTask(CreateTaskCommand command);

  Future<Result<Task>> updateTask(UpdateTaskCommand command);

  /// Mark a task done/undone.
  Future<Result<void>> setDone(String id, bool done);

  Future<Result<void>> deleteTask(String id);
}

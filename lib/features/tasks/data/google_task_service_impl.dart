/// Purpose: [TaskService] backed by Google Tasks (synced to the user's account),
/// replacing the on-device store. The UI and Sophie's AI task tools call this
/// unchanged — only the persistence behind the seam moved to the cloud.
/// Responsibilities: validation + ordering; delegate persistence to the gateway.
/// Dependencies: GoogleTasksGateway.
library;

import '../../../../core/result/failure.dart';
import '../../../../core/result/result.dart';
import '../domain/commands/task_commands.dart';
import '../domain/entities/task.dart';
import '../domain/services/task_service.dart';
import 'google_tasks_gateway.dart';

class GoogleTaskServiceImpl implements TaskService {
  GoogleTaskServiceImpl(this._gateway);

  final GoogleTasksGateway _gateway;

  @override
  Future<Result<List<Task>>> listTasks() async {
    final result = await _gateway.list();
    return result.fold(
      (tasks) => Success(tasks..sort(_compare)),
      (failure) => Err(failure),
    );
  }

  @override
  Future<Result<Task>> createTask(CreateTaskCommand command) {
    if (command.title.trim().isEmpty) {
      return Future.value(const Err(ValidationFailure('Task title cannot be empty.')));
    }
    return _gateway.insert(
      title: command.title.trim(),
      notes: command.notes,
      dueAt: command.dueAt,
      category: command.category,
    );
  }

  @override
  Future<Result<Task>> updateTask(UpdateTaskCommand command) {
    if (command.title.trim().isEmpty) {
      return Future.value(const Err(ValidationFailure('Task title cannot be empty.')));
    }
    return _gateway.updateFields(
      id: command.id,
      title: command.title.trim(),
      notes: command.notes,
      dueAt: command.dueAt,
      category: command.category,
    );
  }

  @override
  Future<Result<void>> setDone(String id, bool done) => _gateway.setStatus(id, done);

  @override
  Future<Result<void>> deleteTask(String id) => _gateway.delete(id);

  /// Incomplete first; then by due date (nulls last); then most recently updated.
  int _compare(Task a, Task b) {
    if (a.done != b.done) return a.done ? 1 : -1;
    final ad = a.dueAt, bd = b.dueAt;
    if (ad != null && bd != null) return ad.compareTo(bd);
    if (ad != null) return -1;
    if (bd != null) return 1;
    return b.createdAt.compareTo(a.createdAt);
  }
}

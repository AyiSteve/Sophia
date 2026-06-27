/// Purpose: Concrete [TaskService] over the on-device [TaskStore].
/// Responsibilities: CRUD + ordering + id/timestamp generation + validation.
/// Dependencies: TaskStore.
library;

import '../../../../core/result/failure.dart';
import '../../../../core/result/result.dart';
import '../domain/commands/task_commands.dart';
import '../domain/entities/task.dart';
import '../domain/services/task_service.dart';
import 'task_store.dart';

class TaskServiceImpl implements TaskService {
  TaskServiceImpl(this._store);

  final TaskStore _store;

  @override
  Future<Result<List<Task>>> listTasks() async {
    final tasks = await _store.loadAll();
    tasks.sort(_compare);
    return Success(tasks);
  }

  @override
  Future<Result<Task>> createTask(CreateTaskCommand command) async {
    if (command.title.trim().isEmpty) {
      return const Err(ValidationFailure('Task title cannot be empty.'));
    }
    final now = DateTime.now();
    final task = Task(
      id: 't${now.microsecondsSinceEpoch}',
      title: command.title.trim(),
      notes: command.notes,
      dueAt: command.dueAt,
      category: command.category,
      createdAt: now,
    );
    final tasks = await _store.loadAll();
    await _store.saveAll([...tasks, task]);
    return Success(task);
  }

  @override
  Future<Result<Task>> updateTask(UpdateTaskCommand command) async {
    if (command.title.trim().isEmpty) {
      return const Err(ValidationFailure('Task title cannot be empty.'));
    }
    final tasks = await _store.loadAll();
    final index = tasks.indexWhere((t) => t.id == command.id);
    if (index == -1) return const Err(NotFoundFailure('Task not found.'));
    final updated = tasks[index].copyWith(
      title: command.title.trim(),
      notes: command.notes,
      dueAt: command.dueAt,
      category: command.category,
    );
    tasks[index] = updated;
    await _store.saveAll(tasks);
    return Success(updated);
  }

  @override
  Future<Result<void>> setDone(String id, bool done) async {
    final tasks = await _store.loadAll();
    final index = tasks.indexWhere((t) => t.id == id);
    if (index == -1) return const Err(NotFoundFailure('Task not found.'));
    tasks[index] = tasks[index].copyWith(done: done);
    await _store.saveAll(tasks);
    return const Success(null);
  }

  @override
  Future<Result<void>> deleteTask(String id) async {
    final tasks = await _store.loadAll();
    tasks.removeWhere((t) => t.id == id);
    await _store.saveAll(tasks);
    return const Success(null);
  }

  /// Incomplete first; then by due date (nulls last); then newest created.
  int _compare(Task a, Task b) {
    if (a.done != b.done) return a.done ? 1 : -1;
    final ad = a.dueAt, bd = b.dueAt;
    if (ad != null && bd != null) return ad.compareTo(bd);
    if (ad != null) return -1;
    if (bd != null) return 1;
    return b.createdAt.compareTo(a.createdAt);
  }
}

/// Purpose: Raw I/O against the Google Tasks API ("gateway") for the user's
/// default task list. Maps the googleapis DTO ↔ the domain [Task].
/// Responsibilities: list/insert/update/patch/delete tasks. No UI, no policy.
/// Google Tasks has no "category" field, so category is encoded into the task's
/// notes as a trailing `[category: …]` marker and stripped back out on read.
/// Dependencies: googleapis Tasks, GoogleApiClient.
library;

import 'package:googleapis/tasks/v1.dart' as gtasks;

import '../../../../core/google/google_api_client.dart';
import '../../../../core/google/google_scopes.dart';
import '../../../../core/result/failure.dart';
import '../../../../core/result/result.dart';
import '../domain/entities/task.dart';

class GoogleTasksGateway {
  GoogleTasksGateway(this._apiClient);

  final GoogleApiClient _apiClient;

  /// The user's default Google Tasks list.
  static const String _list = '@default';

  /// Lists all tasks (completed included) in the default list.
  Future<Result<List<Task>>> list() {
    return _withApi((api) async {
      final response = await api.tasks.list(
        _list,
        showCompleted: true,
        showHidden: true,
        maxResults: 100,
      );
      final items = response.items ?? const <gtasks.Task>[];
      return Success(items.map(_toEntity).whereType<Task>().toList());
    });
  }

  /// Creates a new task and returns it (with the id Google assigned).
  Future<Result<Task>> insert({
    required String title,
    String? notes,
    DateTime? dueAt,
    String? category,
  }) {
    return _withApi((api) async {
      final dto = gtasks.Task()
        ..title = title
        ..notes = _encodeNotes(notes, category)
        ..due = _encodeDue(dueAt)
        ..status = 'needsAction';
      final created = await api.tasks.insert(dto, _list);
      return _require(created);
    });
  }

  /// Updates a task's editable fields, preserving its completed status (we read
  /// the current task first so a plain edit never un-completes it).
  Future<Result<Task>> updateFields({
    required String id,
    required String title,
    String? notes,
    DateTime? dueAt,
    String? category,
  }) {
    return _withApi((api) async {
      final current = await api.tasks.get(_list, id);
      current
        ..title = title
        ..notes = _encodeNotes(notes, category)
        ..due = _encodeDue(dueAt);
      final updated = await api.tasks.update(current, _list, id);
      return _require(updated);
    });
  }

  /// Marks a task complete/incomplete. Google clears the completed timestamp
  /// automatically when status returns to needsAction.
  Future<Result<void>> setStatus(String id, bool done) {
    return _withApi((api) async {
      final patch = gtasks.Task()..status = done ? 'completed' : 'needsAction';
      await api.tasks.patch(patch, _list, id);
      return const Success(null);
    });
  }

  /// Permanently deletes a task.
  Future<Result<void>> delete(String id) {
    return _withApi((api) async {
      await api.tasks.delete(_list, id);
      return const Success(null);
    });
  }

  // --- helpers ---------------------------------------------------------------

  Future<Result<T>> _withApi<T>(
    Future<Result<T>> Function(gtasks.TasksApi api) action,
  ) async {
    final clientResult =
        await _apiClient.authenticatedClient(const [GoogleScopes.tasks]);
    switch (clientResult) {
      case Err(:final failure):
        return Err(failure);
      case Success(:final value):
        try {
          return await action(gtasks.TasksApi(value));
        } catch (e) {
          return Err(NetworkFailure('Tasks API error: $e'));
        }
    }
  }

  Result<Task> _require(gtasks.Task task) {
    final entity = _toEntity(task);
    if (entity == null) {
      return const Err(UnknownFailure('Task was missing required fields.'));
    }
    return Success(entity);
  }

  Task? _toEntity(gtasks.Task task) {
    final id = task.id;
    if (id == null) return null;
    final (notes, category) = _decodeNotes(task.notes);
    final due = task.due == null ? null : DateTime.tryParse(task.due!)?.toLocal();
    final updated =
        task.updated == null ? null : DateTime.tryParse(task.updated!);
    return Task(
      id: id,
      title: (task.title ?? '').isEmpty ? '(untitled)' : task.title!,
      notes: notes,
      dueAt: due,
      category: category,
      done: task.status == 'completed',
      createdAt: updated ?? DateTime.fromMillisecondsSinceEpoch(0),
    );
  }

  /// Google Tasks `due` is an RFC3339 timestamp (only the date is honored).
  String? _encodeDue(DateTime? dueAt) => dueAt?.toUtc().toIso8601String();

  /// Folds [category] into the notes body as a trailing marker line.
  String? _encodeNotes(String? notes, String? category) {
    final base = (notes ?? '').trimRight();
    final cat = (category ?? '').trim();
    if (cat.isEmpty) return base.isEmpty ? null : base;
    final tag = '[category: $cat]';
    return base.isEmpty ? tag : '$base\n$tag';
  }

  static final _categoryLine = RegExp(r'^\[category:\s*(.+)\]$');

  /// Splits a notes body back into (user notes, category).
  (String?, String?) _decodeNotes(String? raw) {
    if (raw == null || raw.isEmpty) return (null, null);
    String? category;
    final kept = <String>[];
    for (final line in raw.split('\n')) {
      final match = _categoryLine.firstMatch(line.trim());
      if (match != null) {
        category = match.group(1)!.trim();
      } else {
        kept.add(line);
      }
    }
    final notes = kept.join('\n').trim();
    return (notes.isEmpty ? null : notes, category);
  }
}

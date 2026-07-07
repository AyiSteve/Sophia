/// Purpose: Tasks screen — list, complete, add, edit, delete.
/// Responsibilities: Render the tasks AsyncValue; delegate writes to providers.
/// Dependencies: flutter, flutter_riverpod, task providers + commands.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/datetime/date_formatting.dart';
import '../../../core/result/failure.dart';
import '../../../core/result/result.dart';
import '../domain/commands/task_commands.dart';
import '../domain/entities/task.dart';
import 'task_providers.dart';

class TasksView extends ConsumerWidget {
  const TasksView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasksAsync = ref.watch(tasksProvider);

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_tasks',
        onPressed: () => _editTask(context, ref, null),
        icon: const Icon(Icons.add),
        label: const Text('Task'),
      ),
      body: tasksAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _Error(error: e),
        data: (tasks) => tasks.isEmpty
            ? const Center(child: Text('No tasks yet. Add one with “Task”.'))
            : ListView.builder(
                padding: const EdgeInsets.only(bottom: 88),
                itemCount: tasks.length,
                itemBuilder: (context, index) =>
                    _TaskTile(task: tasks[index]),
              ),
      ),
    );
  }
}

class _TaskTile extends ConsumerWidget {
  const _TaskTile({required this.task});

  final Task task;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Dismissible(
      key: ValueKey(task.id),
      direction: DismissDirection.endToStart,
      background: Container(
        color: Theme.of(context).colorScheme.errorContainer,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: const Icon(Icons.delete_outline),
      ),
      onDismissed: (_) => ref.read(taskActionsProvider).delete(task.id),
      child: CheckboxListTile(
        controlAffinity: ListTileControlAffinity.leading,
        value: task.done,
        onChanged: (v) =>
            ref.read(taskActionsProvider).setDone(task.id, v ?? false),
        title: Text(
          task.title,
          style: task.done
              ? const TextStyle(
                  decoration: TextDecoration.lineThrough, color: Colors.grey)
              : null,
        ),
        subtitle: _subtitle() == null ? null : Text(_subtitle()!),
        secondary: IconButton(
          icon: const Icon(Icons.edit_outlined),
          onPressed: () => _editTask(context, ref, task),
        ),
      ),
    );
  }

  String? _subtitle() {
    final parts = <String>[];
    if (task.category != null && task.category!.isNotEmpty) {
      parts.add(task.category!);
    }
    if (task.dueAt != null) parts.add('Due ${task.dueAt!.ymd}');
    return parts.isEmpty ? null : parts.join(' · ');
  }
}

Future<void> _editTask(BuildContext context, WidgetRef ref, Task? existing) async {
  final result = await showDialog<_TaskDraft>(
    context: context,
    builder: (_) => _TaskDialog(existing: existing),
  );
  if (result == null) return;
  final actions = ref.read(taskActionsProvider);
  final outcome = existing == null
      ? await actions.create(CreateTaskCommand(
          title: result.title,
          category: result.category,
          dueAt: result.dueAt,
        ))
      : await actions.update(UpdateTaskCommand(
          id: existing.id,
          title: result.title,
          category: result.category,
          dueAt: result.dueAt,
        ));
  // Surface failures instead of silently swallowing them.
  if (outcome case Err(:final failure) when context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Could not save task: ${failure.message}')),
    );
  }
}

class _TaskDraft {
  _TaskDraft(this.title, this.category, this.dueAt);
  final String title;
  final String? category;
  final DateTime? dueAt;
}

class _TaskDialog extends StatefulWidget {
  const _TaskDialog({this.existing});
  final Task? existing;

  @override
  State<_TaskDialog> createState() => _TaskDialogState();
}

class _TaskDialogState extends State<_TaskDialog> {
  final _titleController = TextEditingController();
  final _categoryController = TextEditingController();
  DateTime? _dueAt;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _titleController.text = e.title;
      _categoryController.text = e.category ?? '';
      _dueAt = e.dueAt;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _categoryController.dispose();
    super.dispose();
  }

  Future<void> _pickDue() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueAt ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _dueAt = picked);
  }

  void _submit() {
    if (_titleController.text.trim().isEmpty) return;
    Navigator.of(context).pop(_TaskDraft(
      _titleController.text.trim(),
      _categoryController.text.trim().isEmpty
          ? null
          : _categoryController.text.trim(),
      _dueAt,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existing == null ? 'New task' : 'Edit task'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _titleController,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Task',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _categoryController,
            decoration: const InputDecoration(
              labelText: 'Category (optional)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event),
            title: const Text('Due date'),
            trailing: Text(_dueAt == null ? 'None' : _dueAt!.ymd),
            onTap: _pickDue,
          ),
        ],
      ),
      actions: [
        if (_dueAt != null)
          TextButton(
            onPressed: () => setState(() => _dueAt = null),
            child: const Text('Clear date'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Save')),
      ],
    );
  }
}

class _Error extends StatelessWidget {
  const _Error({required this.error});
  final Object error;

  @override
  Widget build(BuildContext context) {
    final message =
        error is Failure ? (error as Failure).message : error.toString();
    return Center(child: Text(message));
  }
}

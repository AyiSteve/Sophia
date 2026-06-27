/// Purpose: Serializable commands for task mutations. UI and AI both build these.
/// Responsibilities: Carry validated intent for create/update.
/// Dependencies: none (pure Dart).
library;

class CreateTaskCommand {
  const CreateTaskCommand({
    required this.title,
    this.notes,
    this.dueAt,
    this.category,
  });

  final String title;
  final String? notes;
  final DateTime? dueAt;
  final String? category;
}

class UpdateTaskCommand {
  const UpdateTaskCommand({
    required this.id,
    required this.title,
    this.notes,
    this.dueAt,
    this.category,
  });

  final String id;
  final String title;
  final String? notes;
  final DateTime? dueAt;
  final String? category;
}

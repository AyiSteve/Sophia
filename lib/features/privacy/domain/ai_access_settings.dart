/// Purpose: The user's per-service privacy switches controlling what Sophie's
/// AI (Claude) is allowed to read/act on. When a service is off, its tools are
/// withheld from Claude entirely — it cannot see or touch that data.
/// Responsibilities: hold the flags + (de)serialize + copyWith. Default = all on.
/// Dependencies: none (pure Dart).
library;

class AiAccessSettings {
  const AiAccessSettings({
    this.calendar = true,
    this.gmail = true,
    this.tasks = true,
    this.documents = true,
    this.archive = true,
  });

  final bool calendar;
  final bool gmail;
  final bool tasks;
  final bool documents;
  final bool archive;

  AiAccessSettings copyWith({
    bool? calendar,
    bool? gmail,
    bool? tasks,
    bool? documents,
    bool? archive,
  }) =>
      AiAccessSettings(
        calendar: calendar ?? this.calendar,
        gmail: gmail ?? this.gmail,
        tasks: tasks ?? this.tasks,
        documents: documents ?? this.documents,
        archive: archive ?? this.archive,
      );

  Map<String, dynamic> toJson() => {
        'calendar': calendar,
        'gmail': gmail,
        'tasks': tasks,
        'documents': documents,
        'archive': archive,
      };

  factory AiAccessSettings.fromJson(Map<String, dynamic> json) =>
      AiAccessSettings(
        calendar: json['calendar'] as bool? ?? true,
        gmail: json['gmail'] as bool? ?? true,
        tasks: json['tasks'] as bool? ?? true,
        documents: json['documents'] as bool? ?? true,
        archive: json['archive'] as bool? ?? true,
      );

  /// Human-readable names of the services Sophie is currently NOT allowed to use.
  List<String> get disabledLabels => [
        if (!calendar) 'Calendar',
        if (!gmail) 'Gmail',
        if (!tasks) 'Tasks',
        if (!documents) 'Documents',
        if (!archive) 'Archive',
      ];
}

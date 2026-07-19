/// Purpose: The Active Plan — Sophie's primary object. A long-term life
/// commitment (move to a city, plan a wedding, land a job) modeled as a LIVING
/// STATE MACHINE, not a folder of tabs. Each plan is an ordered set of steps
/// with status + dependencies, from which Sophie derives the single next action
/// and what's blocked — so the user never has to hold it all in their head.
/// Responsibilities: hold plan/step fields; (de)serialize; copyWith; derive
/// progress, the single Next step, and the blocked set.
/// Dependencies: none (pure Dart).
library;

/// Lifecycle of a plan.
enum PlanStatus { active, completed, archived }

/// State of a single step. `blocked` is set explicitly (e.g. waiting on someone
/// else); a step is also *implicitly* blocked while its dependencies aren't done.
enum PlanStepStatus { todo, done, blocked }

/// One step of a plan. Google artifacts produced for this step (a calendar
/// event, a doc, an email) are referenced here so the step stays the single
/// unit the user acts on — the Google services never become separate places.
class PlanStep {
  const PlanStep({
    required this.id,
    required this.title,
    this.status = PlanStepStatus.todo,
    this.dependsOn = const [],
    this.dueAt,
    this.notes,
    this.calendarEventId,
    this.docUrl,
  });

  final String id;
  final String title;
  final PlanStepStatus status;

  /// Ids of steps that must be `done` before this one can start.
  final List<String> dependsOn;
  final DateTime? dueAt;
  final String? notes;

  /// Google artifact links created from this step (kept as infrastructure).
  final String? calendarEventId;
  final String? docUrl;

  bool get isDone => status == PlanStepStatus.done;

  PlanStep copyWith({
    String? title,
    PlanStepStatus? status,
    List<String>? dependsOn,
    DateTime? dueAt,
    String? notes,
    String? calendarEventId,
    String? docUrl,
  }) =>
      PlanStep(
        id: id,
        title: title ?? this.title,
        status: status ?? this.status,
        dependsOn: dependsOn ?? this.dependsOn,
        dueAt: dueAt ?? this.dueAt,
        notes: notes ?? this.notes,
        calendarEventId: calendarEventId ?? this.calendarEventId,
        docUrl: docUrl ?? this.docUrl,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'status': status.name,
        'dependsOn': dependsOn,
        'dueAt': dueAt?.toIso8601String(),
        'notes': notes,
        'calendarEventId': calendarEventId,
        'docUrl': docUrl,
      };

  factory PlanStep.fromJson(Map<String, dynamic> json) => PlanStep(
        id: (json['id'] ?? '').toString(),
        title: (json['title'] ?? '').toString(),
        status: PlanStepStatus.values.firstWhere(
          (s) => s.name == json['status'],
          orElse: () => PlanStepStatus.todo,
        ),
        dependsOn: [
          for (final d in (json['dependsOn'] as List? ?? const []))
            d.toString(),
        ],
        dueAt: _parseDate(json['dueAt']),
        notes: json['notes'] as String?,
        calendarEventId: json['calendarEventId'] as String?,
        docUrl: json['docUrl'] as String?,
      );

  static DateTime? _parseDate(Object? raw) =>
      raw is String && raw.isNotEmpty ? DateTime.tryParse(raw) : null;
}

class ActivePlan {
  const ActivePlan({
    required this.id,
    required this.title,
    this.why = '',
    this.targetDate,
    this.status = PlanStatus.active,
    this.steps = const [],
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String title;

  /// Why this commitment matters — grounds the plan and keeps Sophie motivating.
  final String why;
  final DateTime? targetDate;
  final PlanStatus status;
  final List<PlanStep> steps;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// True once Sophie has generated the plan's steps.
  bool get hasPlan => steps.isNotEmpty;

  /// Fraction of steps completed (0–1); 0 when there is no plan yet.
  double get progress {
    if (steps.isEmpty) return 0;
    return steps.where((s) => s.isDone).length / steps.length;
  }

  bool get isComplete => steps.isNotEmpty && steps.every((s) => s.isDone);

  bool _depsMet(PlanStep step) {
    if (step.dependsOn.isEmpty) return true;
    final doneIds = {for (final s in steps) if (s.isDone) s.id};
    return step.dependsOn.every(doneIds.contains);
  }

  /// The single most important thing to do now: the first not-done step that is
  /// neither explicitly blocked nor waiting on an unfinished dependency.
  PlanStep? get nextStep {
    for (final s in steps) {
      if (s.status == PlanStepStatus.todo && _depsMet(s)) return s;
    }
    return null;
  }

  /// Steps the user can't act on yet: explicitly blocked, or waiting on an
  /// unfinished dependency.
  List<PlanStep> get blockedSteps => [
        for (final s in steps)
          if (!s.isDone &&
              (s.status == PlanStepStatus.blocked || !_depsMet(s)))
            s,
      ];

  ActivePlan copyWith({
    String? title,
    String? why,
    DateTime? targetDate,
    PlanStatus? status,
    List<PlanStep>? steps,
    DateTime? updatedAt,
  }) =>
      ActivePlan(
        id: id,
        title: title ?? this.title,
        why: why ?? this.why,
        targetDate: targetDate ?? this.targetDate,
        status: status ?? this.status,
        steps: steps ?? this.steps,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'why': why,
        'targetDate': targetDate?.toIso8601String(),
        'status': status.name,
        'steps': [for (final s in steps) s.toJson()],
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory ActivePlan.fromJson(Map<String, dynamic> json) => ActivePlan(
        id: (json['id'] ?? '').toString(),
        title: (json['title'] ?? '').toString(),
        why: (json['why'] ?? '').toString(),
        targetDate: PlanStep._parseDate(json['targetDate']),
        status: PlanStatus.values.firstWhere(
          (s) => s.name == json['status'],
          orElse: () => PlanStatus.active,
        ),
        steps: [
          for (final s in (json['steps'] as List? ?? const []))
            PlanStep.fromJson((s as Map).cast<String, dynamic>()),
        ],
        createdAt: PlanStep._parseDate(json['createdAt']) ??
            DateTime.fromMillisecondsSinceEpoch(0),
        updatedAt: PlanStep._parseDate(json['updatedAt']) ??
            DateTime.fromMillisecondsSinceEpoch(0),
      );
}

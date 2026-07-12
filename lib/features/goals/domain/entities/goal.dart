/// Purpose: A life goal and its "living plan" — the spine that makes Sophie a
/// life agent rather than a reactive assistant. A goal holds why it matters, an
/// optional target date, an ordered set of milestones, and the concrete next
/// actions Sophie proposes (which can be pushed into the user's tasks).
/// Responsibilities: hold goal fields; (de)serialize; copyWith; derive the
/// single "next step" used by the daily briefing.
/// Dependencies: none (pure Dart).
library;

/// Lifecycle of a goal.
enum GoalStatus { active, achieved, archived }

/// One step of the living plan. [done] flips as the user makes progress.
class Milestone {
  const Milestone({required this.id, required this.title, this.done = false});

  final String id;
  final String title;
  final bool done;

  Milestone copyWith({String? title, bool? done}) =>
      Milestone(id: id, title: title ?? this.title, done: done ?? this.done);

  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'done': done};

  factory Milestone.fromJson(Map<String, dynamic> json) => Milestone(
        id: (json['id'] ?? '').toString(),
        title: (json['title'] ?? '').toString(),
        done: json['done'] == true,
      );
}

/// A concrete next action Sophie proposes toward the goal. [dueInDays] is a
/// relative offset (from when the plan was made) used when materializing it as a
/// task. [added] marks that it has been pushed to the user's task list.
class PlannedAction {
  const PlannedAction({
    required this.title,
    this.dueInDays,
    this.added = false,
  });

  final String title;
  final int? dueInDays;
  final bool added;

  PlannedAction copyWith({bool? added}) => PlannedAction(
        title: title,
        dueInDays: dueInDays,
        added: added ?? this.added,
      );

  Map<String, dynamic> toJson() => {
        'title': title,
        'dueInDays': dueInDays,
        'added': added,
      };

  factory PlannedAction.fromJson(Map<String, dynamic> json) => PlannedAction(
        title: (json['title'] ?? '').toString(),
        dueInDays: (json['dueInDays'] as num?)?.toInt(),
        added: json['added'] == true,
      );
}

class Goal {
  const Goal({
    required this.id,
    required this.title,
    this.why = '',
    this.targetDate,
    this.status = GoalStatus.active,
    this.milestones = const [],
    this.nextActions = const [],
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String title;

  /// Why this goal matters to the user — grounds the plan and keeps Sophie's
  /// nudges motivating rather than mechanical.
  final String why;
  final DateTime? targetDate;
  final GoalStatus status;
  final List<Milestone> milestones;
  final List<PlannedAction> nextActions;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// True once Sophie has generated a plan for this goal.
  bool get hasPlan => milestones.isNotEmpty || nextActions.isNotEmpty;

  /// Fraction of milestones completed (0–1); 0 when there is no plan yet.
  double get progress {
    if (milestones.isEmpty) return 0;
    final done = milestones.where((m) => m.done).length;
    return done / milestones.length;
  }

  /// The single most relevant next step to surface — the first not-yet-added
  /// action, else the first incomplete milestone. Null when nothing remains.
  String? get nextStep {
    for (final a in nextActions) {
      if (!a.added) return a.title;
    }
    for (final m in milestones) {
      if (!m.done) return m.title;
    }
    return null;
  }

  Goal copyWith({
    String? title,
    String? why,
    DateTime? targetDate,
    GoalStatus? status,
    List<Milestone>? milestones,
    List<PlannedAction>? nextActions,
    DateTime? updatedAt,
  }) =>
      Goal(
        id: id,
        title: title ?? this.title,
        why: why ?? this.why,
        targetDate: targetDate ?? this.targetDate,
        status: status ?? this.status,
        milestones: milestones ?? this.milestones,
        nextActions: nextActions ?? this.nextActions,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'why': why,
        'targetDate': targetDate?.toIso8601String(),
        'status': status.name,
        'milestones': [for (final m in milestones) m.toJson()],
        'nextActions': [for (final a in nextActions) a.toJson()],
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory Goal.fromJson(Map<String, dynamic> json) => Goal(
        id: (json['id'] ?? '').toString(),
        title: (json['title'] ?? '').toString(),
        why: (json['why'] ?? '').toString(),
        targetDate: _parseDate(json['targetDate']),
        status: GoalStatus.values.firstWhere(
          (s) => s.name == json['status'],
          orElse: () => GoalStatus.active,
        ),
        milestones: [
          for (final m in (json['milestones'] as List? ?? const []))
            Milestone.fromJson((m as Map).cast<String, dynamic>()),
        ],
        nextActions: [
          for (final a in (json['nextActions'] as List? ?? const []))
            PlannedAction.fromJson((a as Map).cast<String, dynamic>()),
        ],
        createdAt: _parseDate(json['createdAt']) ??
            DateTime.fromMillisecondsSinceEpoch(0),
        updatedAt: _parseDate(json['updatedAt']) ??
            DateTime.fromMillisecondsSinceEpoch(0),
      );

  static DateTime? _parseDate(Object? raw) =>
      raw is String && raw.isNotEmpty ? DateTime.tryParse(raw) : null;
}

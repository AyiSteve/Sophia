/// Purpose: Recurrence options matching Google Calendar's basic repeat choices.
/// Responsibilities: Map a friendly label ↔ an RRULE string.
/// Dependencies: none (pure Dart).
library;

enum EventRecurrence {
  none('Does not repeat', null),
  daily('Daily', 'RRULE:FREQ=DAILY'),
  weekly('Weekly', 'RRULE:FREQ=WEEKLY'),
  monthly('Monthly', 'RRULE:FREQ=MONTHLY'),
  yearly('Yearly', 'RRULE:FREQ=YEARLY');

  const EventRecurrence(this.label, this.rule);

  final String label;
  final String? rule;

  /// Resolve an RRULE string back to one of the presets (defaults to [none]).
  static EventRecurrence fromRule(String? rule) {
    if (rule == null || rule.isEmpty) return none;
    for (final value in values) {
      if (value.rule != null && rule.startsWith(value.rule!)) return value;
    }
    return none;
  }
}

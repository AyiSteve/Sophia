/// Purpose: Tool schemas exposed to Claude for scheduling reminders. These let
/// Sophie proactively remind the user as something approaches — a deadline she
/// spotted in an email, a commitment, or an explicit "remind me" request. The
/// reminder is a local notification that fires at its time even when the app is
/// closed.
/// Responsibilities: Declare the tool contract only; execution lives in the
/// orchestrator.
/// Dependencies: none (plain data).
library;

/// JSON-shaped reminder tool definitions sent to the Claude Messages API.
const List<Map<String, dynamic>> reminderTools = [
  {
    'name': 'set_reminder',
    'description':
        'Schedule a reminder that notifies the user at a specific future time — '
            'even if the app is closed. Use it whenever you notice something '
            'time-sensitive (a deadline in an email, a bill due, a commitment) or '
            'the user asks to be reminded. Resolve relative times against the '
            'current time given in the system prompt and pass a concrete datetime.',
    'input_schema': {
      'type': 'object',
      'properties': {
        'text': {
          'type': 'string',
          'description': 'What to remind the user about (short, user-facing).',
        },
        'when': {
          'type': 'string',
          'description':
              'When to fire, as a local ISO 8601 datetime, e.g. '
                  '2026-09-01T14:30:00.',
        },
      },
      'required': ['text', 'when'],
    },
  },
  {
    'name': 'list_reminders',
    'description': 'List the reminders Sophie has scheduled that have not fired '
        'yet (with their ids, for cancelling).',
    'input_schema': {'type': 'object', 'properties': {}},
  },
  {
    'name': 'cancel_reminder',
    'description': 'Cancel a scheduled reminder by its id (from list_reminders).',
    'input_schema': {
      'type': 'object',
      'properties': {
        'id': {'type': 'integer'},
      },
      'required': ['id'],
    },
  },
];

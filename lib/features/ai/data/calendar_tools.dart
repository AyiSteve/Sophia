/// Purpose: Tool schemas exposed to Claude for full read/write calendar access.
/// These mirror the CalendarService façade — the same operations the UI calls.
/// Responsibilities: Declare the tool contract only; execution lives in the
/// orchestrator.
/// Dependencies: none (plain data).
library;

/// JSON-shaped tool definitions sent to the Claude Messages API.
const List<Map<String, dynamic>> calendarTools = [
  {
    'name': 'list_events',
    'description':
        'List the user\'s Google Calendar events between two datetimes. '
            'Always call this before editing or deleting so you have the event id '
            'and its current fields.',
    'input_schema': {
      'type': 'object',
      'properties': {
        'start': {
          'type': 'string',
          'description': 'Range start, ISO 8601 local, e.g. 2026-06-14T00:00:00',
        },
        'end': {
          'type': 'string',
          'description': 'Range end, ISO 8601 local, e.g. 2026-06-21T00:00:00',
        },
      },
      'required': ['start', 'end'],
    },
  },
  {
    'name': 'create_event',
    'description': 'Create a new event on the user\'s primary Google Calendar.',
    'input_schema': {
      'type': 'object',
      'properties': {
        'title': {'type': 'string'},
        'start': {
          'type': 'string',
          'description': 'ISO 8601 local datetime (or date if all_day).',
        },
        'end': {
          'type': 'string',
          'description': 'ISO 8601 local datetime (or date if all_day).',
        },
        'all_day': {'type': 'boolean'},
        'location': {'type': 'string'},
        'description': {'type': 'string'},
      },
      'required': ['title', 'start', 'end'],
    },
  },
  {
    'name': 'update_event',
    'description':
        'Replace an existing event\'s fields. update_event overwrites all '
            'fields, so include the existing values you are not changing. Get the '
            'event id from list_events first.',
    'input_schema': {
      'type': 'object',
      'properties': {
        'event_id': {'type': 'string'},
        'title': {'type': 'string'},
        'start': {'type': 'string', 'description': 'ISO 8601 local datetime.'},
        'end': {'type': 'string', 'description': 'ISO 8601 local datetime.'},
        'all_day': {'type': 'boolean'},
        'location': {'type': 'string'},
        'description': {'type': 'string'},
      },
      'required': ['event_id', 'title', 'start', 'end'],
    },
  },
  {
    'name': 'delete_event',
    'description':
        'Delete an event from the user\'s primary Google Calendar by id. '
            'Get the id from list_events first.',
    'input_schema': {
      'type': 'object',
      'properties': {
        'event_id': {'type': 'string'},
      },
      'required': ['event_id'],
    },
  },
];

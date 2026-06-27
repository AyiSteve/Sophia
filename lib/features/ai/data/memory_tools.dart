/// Purpose: Tool schema letting Claude save durable facts/preferences about the
/// user, so Sophie learns over time. Read back into the system prompt each turn.
/// Responsibilities: Declare the tool contract only.
/// Dependencies: none (plain data).
library;

const List<Map<String, dynamic>> memoryTools = [
  {
    'name': 'remember',
    'description':
        'Save a durable fact or preference about the user for future '
            'conversations (e.g. "prefers morning meetings", "manager is Jane", '
            '"signs emails as Steve"). Use it whenever you learn something stable '
            'and useful — not one-off details. Keep each note short.',
    'input_schema': {
      'type': 'object',
      'properties': {
        'note': {'type': 'string', 'description': 'The fact to remember.'},
      },
      'required': ['note'],
    },
  },
];

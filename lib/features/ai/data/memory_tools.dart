/// Purpose: Tool schema letting Claude save durable facts/preferences about the
/// user, so Sophie learns over time. Read back into the system prompt each turn.
/// Responsibilities: Declare the tool contract only.
/// Dependencies: none (plain data).
library;

const List<Map<String, dynamic>> memoryTools = [
  {
    'name': 'remember',
    'description':
        'Save a durable thing you have learned about the user, so Sophie gets '
            'more personal over time. Call this WHENEVER you notice a stable '
            'preference, like, dislike, routine, important person, or fact — even '
            'if the user did not explicitly ask you to remember it. Examples: '
            '"loves spicy food" (like), "hates early meetings" (dislike), "goes to '
            'the gym Mon/Wed/Fri" (routine), "wife is Mei" (person), "prefers '
            'concise replies" (preference). Keep each note short and specific. Do '
            'not save one-off details or anything sensitive the user would not '
            'want stored.',
    'input_schema': {
      'type': 'object',
      'properties': {
        'note': {
          'type': 'string',
          'description': 'The short thing to remember, phrased about the user.'
        },
        'category': {
          'type': 'string',
          'enum': ['like', 'dislike', 'routine', 'person', 'preference', 'fact'],
          'description': 'What kind of thing this is.'
        },
      },
      'required': ['note', 'category'],
    },
  },
];

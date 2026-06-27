/// Purpose: Tool schemas letting Claude manage the user's tasks.
/// Responsibilities: Declare the contract only; execution is in the orchestrator.
/// Dependencies: none (plain data).
library;

const List<Map<String, dynamic>> taskTools = [
  {
    'name': 'list_tasks',
    'description': 'List the user\'s tasks (incomplete first).',
    'input_schema': {'type': 'object', 'properties': {}},
  },
  {
    'name': 'create_task',
    'description':
        'Create a to-do task. Use this for "remind me to…" / "I need to…" '
            'requests that are tasks rather than calendar events.',
    'input_schema': {
      'type': 'object',
      'properties': {
        'title': {'type': 'string'},
        'due_date': {
          'type': 'string',
          'description': 'Optional ISO 8601 date (YYYY-MM-DD).',
        },
        'category': {'type': 'string'},
      },
      'required': ['title'],
    },
  },
  {
    'name': 'complete_task',
    'description': 'Mark a task done. Get the id from list_tasks first.',
    'input_schema': {
      'type': 'object',
      'properties': {
        'task_id': {'type': 'string'},
      },
      'required': ['task_id'],
    },
  },
  {
    'name': 'delete_task',
    'description': 'Delete a task. Get the id from list_tasks first.',
    'input_schema': {
      'type': 'object',
      'properties': {
        'task_id': {'type': 'string'},
      },
      'required': ['task_id'],
    },
  },
];

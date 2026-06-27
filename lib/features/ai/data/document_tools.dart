/// Purpose: Tool schemas exposed to Claude for Google Docs access.
/// These mirror the DocumentService façade.
/// Responsibilities: Declare the tool contract only; execution lives in the
/// orchestrator.
/// Dependencies: none (plain data).
library;

/// JSON-shaped document tool definitions sent to the Claude Messages API.
const List<Map<String, dynamic>> documentTools = [
  {
    'name': 'list_documents',
    'description':
        'List the user\'s Google Docs, optionally filtered by a name query. '
            'Use before appending so you have the document id.',
    'input_schema': {
      'type': 'object',
      'properties': {
        'query': {
          'type': 'string',
          'description': 'Optional case-insensitive name filter.',
        },
      },
    },
  },
  {
    'name': 'create_document',
    'description':
        'Create a new Google Doc with a title and optional initial content. '
            'Use markdown-free plain text; include newlines for structure.',
    'input_schema': {
      'type': 'object',
      'properties': {
        'title': {'type': 'string'},
        'content': {
          'type': 'string',
          'description': 'Optional initial body text.',
        },
      },
      'required': ['title'],
    },
  },
  {
    'name': 'append_to_document',
    'description':
        'Append text to the end of an existing Google Doc. Get the id from '
            'list_documents first.',
    'input_schema': {
      'type': 'object',
      'properties': {
        'document_id': {'type': 'string'},
        'text': {'type': 'string'},
      },
      'required': ['document_id', 'text'],
    },
  },
];

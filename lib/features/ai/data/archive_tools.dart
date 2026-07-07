/// Purpose: Tool schemas letting Sophie see and read the user's Archive (saved
/// photos, videos, and files). Read-only — Sophie never deletes archived items.
/// Responsibilities: declare the tool contract only; execution is in the
/// orchestrator.
/// Dependencies: none (plain data).
library;

const List<Map<String, dynamic>> archiveTools = [
  {
    'name': 'list_archive',
    'description':
        'List the items the user has saved in their Archive (photos, videos, '
            'files) — name, type, size, and id. Call this before reading one.',
    'input_schema': {
      'type': 'object',
      'properties': <String, dynamic>{},
    },
  },
  {
    'name': 'read_archive_item',
    'description':
        'Read one archived item by id. Photos are returned as an image you can '
            'see; text files are returned as text. Get the id from list_archive.',
    'input_schema': {
      'type': 'object',
      'properties': {
        'id': {'type': 'string', 'description': 'The archive item id.'},
      },
      'required': ['id'],
    },
  },
];

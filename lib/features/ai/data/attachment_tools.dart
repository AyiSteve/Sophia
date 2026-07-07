/// Purpose: Tool schema for acting on a file the user attached in chat. Only
/// offered to Claude when an attachment is present in the current turn.
/// Responsibilities: declare the tool contract; execution is in the orchestrator.
/// Dependencies: none (plain data).
library;

const List<Map<String, dynamic>> attachmentTools = [
  {
    'name': 'save_attachment_to_archive',
    'description':
        'Save the file the user just attached in this chat into their Archive. '
            'Use when the user asks to keep/save/store the attachment.',
    'input_schema': {
      'type': 'object',
      'properties': <String, dynamic>{},
    },
  },
];

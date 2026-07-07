/// Purpose: Tool schemas exposed to Claude for Gmail access.
/// These mirror the GmailService façade.
/// Responsibilities: Declare the tool contract only; execution lives in the
/// orchestrator.
/// Dependencies: none (plain data).
library;

/// JSON-shaped Gmail tool definitions sent to the Claude Messages API.
const List<Map<String, dynamic>> gmailTools = [
  {
    'name': 'list_emails',
    'description':
        'List recent inbox emails (sender, subject, snippet). Optionally filter '
            'with a Gmail search query like "from:alex" or "is:unread".',
    'input_schema': {
      'type': 'object',
      'properties': {
        'query': {
          'type': 'string',
          'description': 'Optional Gmail search query.',
        },
        'max_results': {'type': 'integer'},
      },
    },
  },
  {
    'name': 'read_email',
    'description':
        'Read the full plain-text body of an email. Get the id from list_emails.',
    'input_schema': {
      'type': 'object',
      'properties': {
        'message_id': {'type': 'string'},
      },
      'required': ['message_id'],
    },
  },
  {
    'name': 'send_email',
    'description':
        'Send a NEW email from the user\'s Gmail account. Confirm the recipient '
            'and intent with the user before sending if there is any ambiguity. '
            'To answer an existing email, use reply_to_email instead.',
    'input_schema': {
      'type': 'object',
      'properties': {
        'to': {'type': 'string', 'description': 'Recipient email address.'},
        'subject': {'type': 'string'},
        'body': {'type': 'string'},
        'attach_file': {
          'type': 'boolean',
          'description':
              'Set true to attach the file the user shared in this chat. Only '
                  'works when an attachment is present.',
        },
      },
      'required': ['to', 'subject', 'body'],
    },
  },
  {
    'name': 'reply_to_email',
    'description':
        'Reply to an existing email in the same Gmail thread (keeps the subject '
            'and threading). Get the message id from list_emails/read_email. '
            'Provide only the reply body.',
    'input_schema': {
      'type': 'object',
      'properties': {
        'message_id': {'type': 'string'},
        'body': {'type': 'string', 'description': 'The reply text.'},
      },
      'required': ['message_id', 'body'],
    },
  },
];

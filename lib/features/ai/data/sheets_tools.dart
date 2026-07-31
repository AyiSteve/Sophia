/// Purpose: Tool schemas exposed to Claude for Google Sheets access — reading
/// and writing spreadsheets, aimed at finance planning (budgets, expense
/// trackers, savings goals).
/// Responsibilities: Declare the tool contract only; execution lives in the
/// orchestrator.
/// Dependencies: none (plain data).
library;

/// JSON-shaped Google Sheets tool definitions sent to the Claude Messages API.
const List<Map<String, dynamic>> sheetsTools = [
  {
    'name': 'list_spreadsheets',
    'description':
        'List the user\'s Google Sheets, optionally filtered by a name query. '
            'Use before reading/appending so you have the spreadsheet id.',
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
    'name': 'read_sheet',
    'description':
        'Read cell values from a spreadsheet. Get the id from list_spreadsheets '
            'first. Returns the tab names plus the rows. Use this to review a '
            'budget, total expenses, or answer questions about the user\'s data.',
    'input_schema': {
      'type': 'object',
      'properties': {
        'spreadsheet_id': {'type': 'string'},
        'range': {
          'type': 'string',
          'description':
              'Optional A1 range or tab name (e.g. "Budget" or "Budget!A1:D50"). '
                  'Omit to read the first tab.',
        },
      },
      'required': ['spreadsheet_id'],
    },
  },
  {
    'name': 'create_spreadsheet',
    'description':
        'Create a new Google Sheet with a title and optional header row. Great '
            'for starting a budget, expense tracker, or savings plan.',
    'input_schema': {
      'type': 'object',
      'properties': {
        'title': {'type': 'string'},
        'headers': {
          'type': 'array',
          'items': {'type': 'string'},
          'description':
              'Optional first-row column headers, e.g. ["Category","Budget","Spent"].',
        },
      },
      'required': ['title'],
    },
  },
  {
    'name': 'append_rows',
    'description':
        'Append one or more rows to the end of a spreadsheet tab — e.g. add new '
            'expense or transaction lines. Get the id from list_spreadsheets first.',
    'input_schema': {
      'type': 'object',
      'properties': {
        'spreadsheet_id': {'type': 'string'},
        'range': {
          'type': 'string',
          'description':
              'Tab name to append to (e.g. "Expenses"). Defaults to the first tab.',
        },
        'rows': {
          'type': 'array',
          'description':
              'Rows to append; each row is an array of cell values. '
                  'e.g. [["Rent", 1500], ["Groceries", 400]].',
          'items': {
            'type': 'array',
            'items': {'type': ['string', 'number', 'boolean']},
          },
        },
      },
      'required': ['spreadsheet_id', 'rows'],
    },
  },
  {
    'name': 'update_cells',
    'description':
        'Write values into an exact A1 range, overwriting what is there — e.g. '
            'set a single budget cell or a block. Get the id from list_spreadsheets '
            'first.',
    'input_schema': {
      'type': 'object',
      'properties': {
        'spreadsheet_id': {'type': 'string'},
        'range': {
          'type': 'string',
          'description': 'A1 range to overwrite, e.g. "Budget!B2" or "Budget!B2:B5".',
        },
        'values': {
          'type': 'array',
          'description':
              'Row-major values matching the range; each row is an array of cells.',
          'items': {
            'type': 'array',
            'items': {'type': ['string', 'number', 'boolean']},
          },
        },
      },
      'required': ['spreadsheet_id', 'range', 'values'],
    },
  },
];

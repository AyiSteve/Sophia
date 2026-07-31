/// Purpose: Single source of truth for the Google OAuth scopes Sophie requests.
/// Responsibilities: Name each scope and the bundle requested at sign-in.
/// Dependencies: none.
///
/// Least-privilege note: `drive.file` only grants access to files the user
/// opens with, or that are created by, Sophie — not the whole Drive.
library;

class GoogleScopes {
  GoogleScopes._();

  /// Read/write Google Calendar events.
  static const String calendar = 'https://www.googleapis.com/auth/calendar';

  /// Per-file Drive access (only Sophie-created/opened files).
  static const String driveFile = 'https://www.googleapis.com/auth/drive.file';

  /// Read/write Google Docs documents (any doc the user can access).
  static const String documents = 'https://www.googleapis.com/auth/documents';

  /// Read/write Google Sheets spreadsheets (any sheet the user can access) —
  /// used for budgets, expense trackers, and other finance planning.
  static const String spreadsheets =
      'https://www.googleapis.com/auth/spreadsheets';

  /// Read-only Drive file metadata — lets Sophie *list* all of the user's Docs
  /// (names/ids/links), not just the ones it created. Editing still flows
  /// through the broad `documents` scope above.
  static const String driveMetadataReadonly =
      'https://www.googleapis.com/auth/drive.metadata.readonly';

  /// Read Gmail messages (list inbox, read bodies).
  static const String gmailReadonly =
      'https://www.googleapis.com/auth/gmail.readonly';

  /// Send Gmail messages on the user's behalf.
  static const String gmailSend =
      'https://www.googleapis.com/auth/gmail.send';

  /// Read/write the user's Google Tasks.
  static const String tasks = 'https://www.googleapis.com/auth/tasks';

  /// All scopes requested for the MVP.
  ///
  /// TODO(incremental-auth): move Calendar/Drive/Docs/Gmail to lazy per-feature
  /// requests rather than asking for everything at sign-in.
  static const List<String> all = [
    calendar,
    driveFile,
    documents,
    spreadsheets,
    driveMetadataReadonly,
    gmailReadonly,
    gmailSend,
    tasks,
  ];
}

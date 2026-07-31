/// Purpose: Domain entities for Google Sheets access — a spreadsheet reference
/// and a read result (values + the tab names).
/// Responsibilities: hold data only; no I/O.
/// Dependencies: none (pure Dart).
library;

/// A reference to one of the user's Google Sheets.
class SophieSheet {
  const SophieSheet({
    required this.id,
    required this.title,
    this.webViewLink,
    this.modifiedAt,
  });

  final String id;
  final String title;
  final String? webViewLink;
  final DateTime? modifiedAt;
}

/// The values read from a spreadsheet range, plus the workbook's tab names (so
/// Claude knows which tabs exist without a second call).
class SheetRead {
  const SheetRead({
    required this.range,
    required this.values,
    required this.tabTitles,
  });

  /// The A1 range the values came from (e.g. "Budget!A1:D20").
  final String range;

  /// Row-major cell values as strings.
  final List<List<String>> values;

  /// All tab (sheet) titles in the workbook.
  final List<String> tabTitles;
}

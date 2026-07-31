/// Purpose: Raw I/O against the Google Sheets + Drive APIs ("gateway").
/// Responsibilities: list spreadsheets (Drive), read values, create a workbook,
/// append rows, and update a range (Sheets API). Map DTOs → domain entities.
/// No UI, no business rules.
/// Dependencies: googleapis Sheets + Drive, GoogleApiClient.
library;

import 'package:googleapis/drive/v3.dart' as gdrive;
import 'package:googleapis/sheets/v4.dart' as gsheets;

import '../../../../core/google/google_api_client.dart';
import '../../../../core/google/google_scopes.dart';
import '../../../../core/result/failure.dart';
import '../../../../core/result/result.dart';
import '../domain/entities/sophie_sheet.dart';

class GoogleSheetsGateway {
  GoogleSheetsGateway(this._apiClient);

  final GoogleApiClient _apiClient;

  static const String _sheetMimeType =
      'application/vnd.google-apps.spreadsheet';

  /// Lists Google Sheets, optionally filtered by a name [query].
  Future<Result<List<SophieSheet>>> list(String? query) {
    return _withClients((sheets, drive) async {
      var q = "mimeType='$_sheetMimeType' and trashed=false";
      final trimmed = query?.trim() ?? '';
      if (trimmed.isNotEmpty) {
        q += " and name contains '${trimmed.replaceAll("'", "\\'")}'";
      }
      final response = await drive.files.list(
        q: q,
        orderBy: 'modifiedTime desc',
        $fields: 'files(id,name,modifiedTime,webViewLink)',
        pageSize: 50,
      );
      final list = [
        for (final file in response.files ?? const <gdrive.File>[])
          if (file.id != null)
            SophieSheet(
              id: file.id!,
              title: file.name ?? 'Untitled',
              webViewLink: file.webViewLink,
              modifiedAt: file.modifiedTime?.toLocal(),
            ),
      ];
      return Success(list);
    });
  }

  /// Reads cell values from [spreadsheetId]. If [range] is null, reads the first
  /// tab. Also returns every tab's title.
  Future<Result<SheetRead>> read(String spreadsheetId, {String? range}) {
    return _withClients((sheets, drive) async {
      final meta = await sheets.spreadsheets.get(spreadsheetId);
      final tabs = [
        for (final s in meta.sheets ?? const <gsheets.Sheet>[])
          s.properties?.title ?? '',
      ].where((t) => t.isNotEmpty).toList();

      final effectiveRange =
          (range != null && range.trim().isNotEmpty) ? range.trim() : tabs.first;
      final vr = await sheets.spreadsheets.values
          .get(spreadsheetId, effectiveRange);
      final values = [
        for (final row in vr.values ?? const <List<Object?>>[])
          [for (final cell in row) (cell ?? '').toString()],
      ];
      return Success(SheetRead(
        range: vr.range ?? effectiveRange,
        values: values,
        tabTitles: tabs,
      ));
    });
  }

  /// Creates a new spreadsheet titled [title]. If [headers] are given, they are
  /// written as the first row of the first tab.
  Future<Result<SophieSheet>> create(String title, {List<String>? headers}) {
    return _withClients((sheets, drive) async {
      final created = await sheets.spreadsheets.create(
        gsheets.Spreadsheet(
          properties: gsheets.SpreadsheetProperties(title: title),
        ),
      );
      final id = created.spreadsheetId;
      if (id == null) {
        return const Err(UnknownFailure('Spreadsheet created without an id.'));
      }
      if (headers != null && headers.isNotEmpty) {
        await sheets.spreadsheets.values.update(
          gsheets.ValueRange(values: [headers]),
          id,
          'A1',
          valueInputOption: 'USER_ENTERED',
        );
      }
      return Success(SophieSheet(
        id: id,
        title: title,
        webViewLink: created.spreadsheetUrl,
      ));
    });
  }

  /// Appends [rows] to the end of the table in [range] (a tab name like
  /// "Budget" or an A1 range). Returns the number of appended rows.
  Future<Result<int>> appendRows(
      String spreadsheetId, String range, List<List<Object?>> rows) {
    return _withClients((sheets, drive) async {
      final resp = await sheets.spreadsheets.values.append(
        gsheets.ValueRange(values: rows),
        spreadsheetId,
        range,
        valueInputOption: 'USER_ENTERED',
        insertDataOption: 'INSERT_ROWS',
      );
      final updated = resp.updates?.updatedRows ?? rows.length;
      return Success(updated);
    });
  }

  /// Writes [rows] into the exact [range] (e.g. "Budget!B2:B2"), overwriting.
  Future<Result<void>> updateRange(
      String spreadsheetId, String range, List<List<Object?>> rows) {
    return _withClients((sheets, drive) async {
      await sheets.spreadsheets.values.update(
        gsheets.ValueRange(values: rows),
        spreadsheetId,
        range,
        valueInputOption: 'USER_ENTERED',
      );
      return const Success(null);
    });
  }

  Future<Result<T>> _withClients<T>(
    Future<Result<T>> Function(gsheets.SheetsApi sheets, gdrive.DriveApi drive)
        action,
  ) async {
    final clientResult = await _apiClient.authenticatedClient(const [
      GoogleScopes.spreadsheets,
      GoogleScopes.driveMetadataReadonly,
      GoogleScopes.driveFile,
    ]);
    switch (clientResult) {
      case Err(:final failure):
        return Err(failure);
      case Success(:final value):
        try {
          return await action(gsheets.SheetsApi(value), gdrive.DriveApi(value));
        } catch (e) {
          return Err(NetworkFailure('Sheets/Drive API error: $e'));
        }
    }
  }
}

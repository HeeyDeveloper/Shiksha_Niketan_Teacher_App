import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

class ExportService {
  // Brand colors matching the app's theme
  static const _headerBg = '#5A1C0B';    // deep school red
  static const _headerFg = '#FFFFFF';    // white text

  /// Exports data to a styled .xlsx file with highlighted headers.
  Future<String?> exportToCsv({
    required String filename,
    required List<String> headers,
    required List<List<dynamic>> rows,
  }) async {
    try {
      final excel = Excel.createExcel();
      final sheetName = excel.getDefaultSheet() ?? 'Sheet1';
      final sheet = excel[sheetName];

      // ── Header row ─────────────────────────────────────────────────────────
      final headerStyle = CellStyle(
        bold: true,
        fontColorHex: ExcelColor.fromHexString(_headerFg),
        backgroundColorHex: ExcelColor.fromHexString(_headerBg),
        horizontalAlign: HorizontalAlign.Center,
        verticalAlign: VerticalAlign.Center,
        textWrapping: TextWrapping.WrapText,
      );

      for (int col = 0; col < headers.length; col++) {
        final cell = sheet.cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 0));
        cell.value = TextCellValue(headers[col]);
        cell.cellStyle = headerStyle;
        // Auto-set a reasonable column width
        sheet.setColumnWidth(col, 22.0);
      }

      // ── Data rows ──────────────────────────────────────────────────────────
      for (int row = 0; row < rows.length; row++) {
        for (int col = 0; col < rows[row].length; col++) {
          final cell = sheet.cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row + 1));
          final value = rows[row][col];
          if (value == null) {
            cell.value = TextCellValue('');
          } else if (value is int) {
            cell.value = IntCellValue(value);
          } else if (value is double) {
            cell.value = DoubleCellValue(value);
          } else {
            cell.value = TextCellValue(value.toString());
          }
          // Zebra striping for readability
          if (row.isOdd) {
            cell.cellStyle = CellStyle(
              backgroundColorHex: ExcelColor.fromHexString('#F9F0ED'),
            );
          }
        }
      }

      final bytes = excel.encode();
      if (bytes == null) throw Exception('Failed to encode Excel file');

      return await downloadFile(
        filename: '$filename.xlsx',
        bytes: Uint8List.fromList(bytes),
        extension: 'xlsx',
      );
    } catch (e) {
      debugPrint('Excel Export Error: $e');
      return null;
    }
  }

  /// Triggers a native "Save As" dialog for any file content.
  Future<String?> downloadFile({
    required String filename,
    required Uint8List bytes,
    required String extension,
  }) async {
    try {
      String? outputFile = await FilePicker.platform.saveFile(
        dialogTitle: 'Save ${extension.toUpperCase()} File',
        fileName: filename.endsWith('.$extension') ? filename : '$filename.$extension',
        type: FileType.custom,
        allowedExtensions: [extension],
        bytes: bytes,
      );
      return outputFile;
    } catch (e) {
      debugPrint('File Download Error: $e');
      // errno 32 = file is locked by another process (e.g., open in Excel)
      if (e.toString().contains('errno = 32') || e.toString().contains('being used by another process')) {
        throw Exception('The file is currently open in Excel.\nPlease close it and try again.');
      }
      rethrow;
    }
  }
}

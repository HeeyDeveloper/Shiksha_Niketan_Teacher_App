import 'package:csv/csv.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

class ExportService {
  /// Exports data to CSV and triggers a native "Save As" dialog on Windows.
  /// Returns the saved file path if successful, otherwise null.
  Future<String?> exportToCsv({
    required String filename,
    required List<String> headers,
    required List<List<dynamic>> rows,
  }) async {
    try {
      List<List<dynamic>> csvData = [headers, ...rows];
      String csvString = const ListToCsvConverter().convert(csvData);
      return await downloadFile(
        filename: '$filename.csv',
        bytes: Uint8List.fromList(csvString.codeUnits),
        extension: 'csv',
      );
    } catch (e) {
      debugPrint('CSV Export Error: $e');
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
      return null;
    }
  }
}

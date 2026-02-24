import 'dart:io';
import 'package:csv/csv.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

class ExportService {
  Future<void> exportToCsv({
    required String filename,
    required List<String> headers,
    required List<List<dynamic>> rows,
  }) async {
    List<List<dynamic>> csvData = [headers, ...rows];
    String csvString = ListToCsvConverter().convert(csvData);

    final directory = await getTemporaryDirectory();
    final path = "${directory.path}/$filename.csv";
    final file = File(path);
    await file.writeAsString(csvString);

    await Share.shareXFiles([XFile(path)], text: 'Exported $filename');
  }
}

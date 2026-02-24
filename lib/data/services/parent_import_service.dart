import 'dart:io';
import 'package:csv/csv.dart';
import 'package:file_picker/file_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'export_service.dart';

class ParentImportService {
  final _supabase = Supabase.instance.client;

  Future<int> importParentsFromCsv() async {
    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv'],
      );

      if (result == null) return 0;

      final file = File(result.files.single.path!);
      final input = file.readAsStringSync();
      final List<List<dynamic>> rows = CsvToListConverter().convert(input);

      if (rows.length <= 1) return 0; // Only headers or empty

      int importCount = 0;
      // Skip header row
      for (var i = 1; i < rows.length; i++) {
        final row = rows[i];
        if (row.length < 2) continue;

        final String name = row[0].toString();
        final String phone = row[1].toString();
        final String? email = row.length > 2 ? row[2].toString() : null;

        // Upsert by phone number
        final existing = await _supabase.from('parents')
            .select()
            .eq('phone_number', phone)
            .maybeSingle();

        if (existing != null) {
          await _supabase.from('parents').update({
            'parent_name': name,
            'email': email,
          }).eq('id', existing['id']);
        } else {
          await _supabase.from('parents').insert({
            'parent_name': name,
            'phone_number': phone,
            'email': email,
          });
        }
        
        importCount++;
      }
      return importCount;
    } catch (e) {
      rethrow;
    }
  }

  Future<void> downloadTemplate() async {
    final headers = ['Parent Name', 'Phone Number', 'Email'];
    final rows = [
      ['John Doe', '9876543210', 'john@example.com'],
      ['Jane Smith', '8800112233', 'jane@example.com'],
    ];

    await ExportService().exportToCsv(
      filename: 'Parent_Import_Template',
      headers: headers,
      rows: rows,
    );
  }
}

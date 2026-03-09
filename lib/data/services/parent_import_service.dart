import 'dart:io';
import 'package:csv/csv.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'export_service.dart';

class ParentImportService {
  final _supabase = Supabase.instance.client;

  // Returns a map with 'inserted' and 'updated' counts
  Future<Map<String, int>> importParentsFromCsv(File file) async {
    try {
      final input = file.readAsStringSync();
      final List<List<dynamic>> rows = CsvToListConverter().convert(input);

      if (rows.length <= 1) {
        return {'inserted': 0, 'updated': 0}; // Only headers or empty
      }

      int insertedCount = 0;
      int updatedCount = 0;
      
      // Skip header row
      for (var i = 1; i < rows.length; i++) {
        final row = rows[i];
        if (row.length < 3) continue; // Minimum: Father Name, Mother Name, Phone

        final String fatherName = row[0].toString();
        final String motherName = row[1].toString();
        final String phone = row[2].toString();
        final String? email = row.length > 3 ? row[3].toString() : null;

        // Upsert by phone number
        final existing = await _supabase.from('parents')
            .select()
            .eq('phone_number', phone)
            .maybeSingle();

        if (existing != null) {
          await _supabase.from('parents').update({
            'parent_name': fatherName,
            'father_name': fatherName,
            'mother_name': motherName,
            'email': email,
          }).eq('id', existing['id']);
          updatedCount++;
        } else {
          await _supabase.from('parents').insert({
            'parent_name': fatherName,
            'father_name': fatherName,
            'mother_name': motherName,
            'phone_number': phone,
            'email': email,
          });
          insertedCount++;
        }
      }
      
      return {
        'inserted': insertedCount,
        'updated': updatedCount,
      };
    } catch (e, stack) {
      debugPrint('ParentImport: Exception caught! Error: $e');
      debugPrint('ParentImport: Stacktrace: $stack');
      rethrow;
    }
  }

  Future<void> downloadTemplate() async {
    final headers = ['Father Name', 'Mother Name', 'Phone Number', 'Email'];
    final rows = [
      ['John Doe', 'Jane Doe', '9876543210', 'john@example.com'],
      ['Robert Smith', 'Emma Smith', '8800112233', 'robert@example.com'],
    ];

    await ExportService().exportToCsv(
      filename: 'Parent_Import_Template',
      headers: headers,
      rows: rows,
    );
  }
}

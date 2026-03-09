import 'package:supabase/supabase.dart';
import 'dart:io';

void main() async {
  final supabase = SupabaseClient(
    Platform.environment['SUPABASE_URL'] ?? 'http://127.0.0.1:54321', // Use actual env or local
    Platform.environment['SUPABASE_SERVICE_ROLE_KEY'] ?? 'your_key'
  );
  // Just print the query string syntax we'll use
  print('Query: *, students(full_name, father_name, parents(parent_name), student_academic_records(class_name, academic_years!inner(id)))');
}

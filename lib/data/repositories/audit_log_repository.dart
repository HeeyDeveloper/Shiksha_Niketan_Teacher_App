import 'package:supabase_flutter/supabase_flutter.dart';

class AuditLogRepository {
  final _supabase = Supabase.instance.client;

  Future<void> logAction({
    required String actionType,
    required String moduleName,
    String? recordId,
    Map<String, dynamic>? oldValue,
    Map<String, dynamic>? newValue,
    String? reason,
  }) async {
    final user = _supabase.auth.currentUser;
    if (user == null) return;

    await _supabase.from('audit_logs').insert({
      'user_id': user.id,
      'action_type': actionType,
      'module_name': moduleName,
      'record_id': recordId,
      'old_value': oldValue,
      'new_value': newValue,
      'reason': reason,
      'timestamp': DateTime.now().toIso8601String(),
    });
  }

  Future<List<Map<String, dynamic>>> getLogs() async {
    final response = await _supabase
        .from('audit_logs')
        .select('*, profiles(full_name)')
        .order('timestamp', ascending: false)
        .limit(100);
    return List<Map<String, dynamic>>.from(response);
  }
}

import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/resignation_model.dart';

class ResignationRepository {
  final _supabase = Supabase.instance.client;

  Future<void> submitResignation({
    required DateTime lastWorkingDay,
    required String reason,
  }) async {
    final userId = _supabase.auth.currentUser!.id;
    await _supabase.from('resignations').insert({
      'user_id': userId,
      'last_working_day': lastWorkingDay.toIso8601String().split('T')[0],
      'reason': reason,
    });
  }

  Future<List<ResignationModel>> getAllResignations() async {
    final data = await _supabase
        .from('resignations')
        .select('*, profiles!resignations_user_id_fkey(full_name)')
        .order('created_at', ascending: false);
    
    return (data as List).map((json) => ResignationModel.fromJson(json)).toList();
  }

  Future<ResignationModel?> getResignationStatusForUser(String userId) async {
    final data = await _supabase
        .from('resignations')
        .select('*, profiles!resignations_user_id_fkey(full_name)')
        .eq('user_id', userId)
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();
    
    if (data == null) return null;
    return ResignationModel.fromJson(data);
  }

  Future<void> updateResignationStatus({
    required String resignationId,
    required ResignationStatus status,
    String? notes,
  }) async {
    final adminId = _supabase.auth.currentUser!.id;
    await _supabase.from('resignations').update({
      'status': status.name,
      'reviewed_by': adminId,
      'review_notes': notes,
      'reviewed_at': DateTime.now().toIso8601String(),
    }).eq('id', resignationId);
  }
}

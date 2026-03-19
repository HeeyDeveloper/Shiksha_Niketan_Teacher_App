import 'package:supabase_flutter/supabase_flutter.dart';
import './audit_log_repository.dart';
import '../services/notification_service.dart';

class ShiftSwapRepository {
  final _supabase = Supabase.instance.client;
  final _audit = AuditLogRepository();
  final _notifications = NotificationService();

  Future<void> requestSwap({
    required String requesterId,
    required DateTime targetDate,
    required String reason,
  }) async {
    final Map<String, dynamic> request = {
      'requester_id': requesterId,
      'target_date': targetDate.toIso8601String().split('T')[0],
      'reason': reason,
      'status': 'pending',
      'created_at': DateTime.now().toIso8601String(),
    };

    final inserted = await _supabase.from('shift_swap_requests').insert(request).select().single();

    await _notifications.notifyAdmins(
      title: 'New Shift Swap Request',
      message: 'A staff member has requested a shift swap for ${request['target_date']}.',
      type: 'shift_swap',
    );

    await _audit.logAction(
      actionType: 'INSERT',
      moduleName: 'SHIFT_SWAP',
      recordId: inserted['id'].toString(),
      newValue: request,
      reason: 'Staff requested shift swap',
    );
  }

  Future<List<Map<String, dynamic>>> getMyRequests(String userId) async {
    final response = await _supabase
        .from('shift_swap_requests')
        .select()
        .eq('requester_id', userId)
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(response);
  }

  Future<List<Map<String, dynamic>>> getAllPendingRequests() async {
    final response = await _supabase
        .from('shift_swap_requests')
        .select('*, profiles!shift_swap_requests_requester_id_fkey(full_name)')
        .eq('status', 'pending')
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(response);
  }

  Future<void> updateRequestStatus({
    required String requestId,
    required String status,
    String? adminRemarks,
  }) async {
    final userId = _supabase.auth.currentUser?.id;
    final update = {
      'status': status,
      'admin_remarks': adminRemarks,
      'reviewed_by': userId,
      'reviewed_at': DateTime.now().toIso8601String(),
    };

    final updated = await _supabase
        .from('shift_swap_requests')
        .update(update)
        .eq('id', requestId)
        .select()
        .single();

    await _supabase.from('notifications').insert({
      'user_id': updated['requester_id'],
      'title': 'Shift Swap ${status.toUpperCase()}',
      'message': 'Your shift swap request for ${updated['target_date']} was $status. Remarks: ${adminRemarks ?? "None"}',
      'type': 'shift_swap',
    });

    await _audit.logAction(
      actionType: 'UPDATE',
      moduleName: 'SHIFT_SWAP',
      recordId: requestId,
      newValue: update,
      reason: 'Admin $status shift swap request',
    );
  }
}

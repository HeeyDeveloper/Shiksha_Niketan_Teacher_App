import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/foundation.dart';
import '../models/leave_model.dart';
import '../models/leave_balance_model.dart';
import '../services/whatsapp_service.dart';
import './audit_log_repository.dart';

class LeaveRepository {
  final _supabase = Supabase.instance.client;

  Future<void> applyForLeave(LeaveRequestModel leave) async {
    await _supabase.from('leave_requests').insert(leave.toJson());
    
    // Rule 6: Notifications for leave submission (Push + WhatsApp)
    try {
      final admins = await _supabase.from('profiles').select('id').eq('role', 'admin');
      
      if (admins is List && admins.isNotEmpty) {
        final List<Map<String, dynamic>> notifications = (admins as List).map((admin) => {
          'user_id': admin['id'],
          'title': 'New Leave Request',
          'message': 'A new leave request has been submitted by a staff member.',
          'type': 'leave',
          'is_read': false,
        }).toList();

        await _supabase.from('notifications').insert(notifications);
        
        // Rule 6: WhatsApp broadcast to admins
        await WhatsAppService().broadcastToAdmins(
          message: 'Rule 6 ALERT: A new leave request has been submitted and requires review in the Admin Panel.',
        );
      }
    } catch (e) {
      debugPrint('Error broadcasting notifications to admins: $e');
    }
  }

  Future<List<LeaveRequestModel>> getMyLeaves(String userId) async {
    final response = await _supabase
        .from('leave_requests')
        .select()
        .eq('user_id', userId)
        .order('applied_at', ascending: false);
    
    return (response as List).map((json) => LeaveRequestModel.fromJson(json)).toList();
  }

  Future<List<Map<String, dynamic>>> getAllLeaves() async {
    final response = await _supabase
        .from('leave_requests')
        .select('*, profiles(full_name)')
        .order('applied_at', ascending: false);
    
    return (response as List).map((e) => e as Map<String, dynamic>).toList();
  }

  Future<void> updateLeaveStatus({
    required String leaveId,
    required LeaveStatus status,
    String? remarks,
    required String adminId,
  }) async {
    final leave = await _supabase.from('leave_requests').select('user_id, status').eq('id', leaveId).single();
    final String oldStatus = leave['status'];
    final String newStatusStr = status.toString().split('.').last;

    await _supabase.from('leave_requests').update({
      'status': newStatusStr,
      'admin_remarks': remarks,
      'reviewed_at': DateTime.now().toIso8601String(),
      'reviewed_by': adminId,
    }).eq('id', leaveId);

    // Rule 6: Notify teacher (Push + WhatsApp)
    await _supabase.from('notifications').insert({
      'user_id': leave['user_id'],
      'title': 'Leave Request ${newStatusStr.toUpperCase()}',
      'message': 'Your leave request has been ${newStatusStr}. Remarks: ${remarks ?? "None"}',
      'type': 'leave',
    });

    await WhatsAppService().sendNotification(
      userId: leave['user_id'],
      message: 'Rule 6 UPDATE: Your leave request from ${leaveId.substring(0, 5)}... has been $newStatusStr. Admin Remarks: ${remarks ?? "No remarks"}.',
    );

    // Feature 11: Deduct from balance if approved and type is casual
    if (status == LeaveStatus.approved) {
      try {
        final fullLeave = await _supabase.from('leave_requests').select().eq('id', leaveId).single();
        if (fullLeave['leave_type'] == 'casual') {
          final startDate = DateTime.parse(fullLeave['start_date']);
          final endDate = DateTime.parse(fullLeave['end_date']);
          final days = endDate.difference(startDate).inDays + 1.0;
          
          final activeYear = await _supabase.from('academic_years').select('id').eq('is_active', true).single();
          
          await updateBalance(
            userId: leave['user_id'],
            academicYearId: activeYear['id'],
            leaveType: 'casual',
            amount: -days,
            reason: 'Deduction for approved leave ($leaveId)',
            adminId: adminId,
          );

          // Recalculate monthly eligibility reactively
          final monthKey = "${startDate.year}-${startDate.month.toString().padLeft(2, '0')}";
          await recalculateMonthlyEligibility(leave['user_id'], activeYear['id'], monthKey);
        }
      } catch (e) {
        debugPrint('Error deducting leave balance: $e');
      }
    }

    // Rule 6: Audit Log (Admin modification)
    await AuditLogRepository().logAction(
      actionType: 'UPDATE',
      moduleName: 'LEAVE_MANAGEMENT',
      recordId: leaveId,
      oldValue: {'status': oldStatus},
      newValue: {'status': newStatusStr, 'remarks': remarks},
      reason: 'Admin $newStatusStr leave request. Remarks: $remarks',
    );
  }

  Future<void> updateLeavesStatusBulk({
    required List<String> leaveIds,
    required LeaveStatus status,
    String? remarks,
    required String adminId,
  }) async {
    final String newStatusStr = status.toString().split('.').last;

    // Fetch leaves before update to get metadata for recalculation
    final leavesData = await _supabase.from('leave_requests').select('id, user_id, start_date').inFilter('id', leaveIds);

    await _supabase.from('leave_requests').update({
      'status': newStatusStr,
      'admin_remarks': remarks,
      'reviewed_at': DateTime.now().toIso8601String(),
      'reviewed_by': adminId,
    }).inFilter('id', leaveIds);

    // If approved, handle balance and eligibility
    if (status == LeaveStatus.approved) {
      final activeYear = await _supabase.from('academic_years').select('id').eq('is_active', true).single();
      
      for (var l in leavesData) {
        final fullLeave = await _supabase.from('leave_requests').select().eq('id', l['id']).single();
        if (fullLeave['leave_type'] == 'casual') {
          final startDate = DateTime.parse(fullLeave['start_date']);
          final endDate = DateTime.parse(fullLeave['end_date']);
          final days = endDate.difference(startDate).inDays + 1.0;

          await updateBalance(
            userId: fullLeave['user_id'],
            academicYearId: activeYear['id'],
            leaveType: 'casual',
            amount: -days,
            reason: 'Deduction for approved leave (${fullLeave['id']})',
            adminId: adminId,
          );

          final monthKey = "${startDate.year}-${startDate.month.toString().padLeft(2, '0')}";
          await recalculateMonthlyEligibility(fullLeave['user_id'], activeYear['id'], monthKey);
        }
      }
    }

    await AuditLogRepository().logAction(
      actionType: 'BULK_UPDATE',
      moduleName: 'LEAVE_MANAGEMENT',
      recordId: leaveIds.join(','),
      newValue: {'status': newStatusStr, 'remarks': remarks, 'count': leaveIds.length},
      reason: 'Admin bulk $newStatusStr ${leaveIds.length} leave requests.',
    );
  }

  Future<LeaveBalanceModel?> getLeaveBalance(String userId, String academicYearId, String leaveType) async {
    final response = await _supabase
        .from('leave_balances')
        .select()
        .eq('user_id', userId)
        .eq('academic_year_id', academicYearId)
        .eq('leave_type', leaveType)
        .maybeSingle();

    if (response == null) return null;
    return LeaveBalanceModel.fromJson(response);
  }

  Future<void> updateBalance({
    required String userId,
    required String academicYearId,
    required String leaveType,
    required double amount,
    required String reason,
    String? adminId,
    bool isAccumulation = false,
  }) async {
    final existing = await getLeaveBalance(userId, academicYearId, leaveType);

    if (existing == null) {
      final newBalance = await _supabase.from('leave_balances').insert({
        'user_id': userId,
        'academic_year_id': academicYearId,
        'leave_type': leaveType,
        'current_balance': isAccumulation ? 0 : amount,
        'accumulated_balance': isAccumulation ? amount : amount,
      }).select().single();

      await _supabase.from('leave_transactions').insert({
        'balance_id': newBalance['id'],
        'transaction_type': 'credit',
        'amount': amount,
        'reason': reason,
        'admin_id': adminId,
      });
    } else {
      await _supabase.from('leave_balances').update({
        'current_balance': existing.currentBalance + (isAccumulation ? 0 : amount),
        'accumulated_balance': existing.accumulatedBalance + amount,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', existing.id);

      await _supabase.from('leave_transactions').insert({
        'balance_id': existing.id,
        'transaction_type': amount > 0 ? 'credit' : 'debit',
        'amount': amount.abs(),
        'reason': reason,
        'admin_id': adminId,
      });
    }
  }

  Future<void> checkAndCreditMonthlyCL(String userId, String academicYearId) async {
    final now = DateTime.now();
    final monthKey = "${now.year}-${now.month.toString().padLeft(2, '0')}";
    
    final balance = await getLeaveBalance(userId, academicYearId, 'casual');
    if (balance != null && balance.monthlyAccruals.containsKey(monthKey)) {
      return; // Already initiated for this month
    }

    // Rule: Always credit +1 CL at the start, then check eligibility
    if (balance == null) {
      final newBalanceId = (await _supabase.from('leave_balances').insert({
        'user_id': userId,
        'academic_year_id': academicYearId,
        'leave_type': 'casual',
        'current_balance': 1.0,
        'accumulated_balance': 1.0,
        'monthly_accruals': {monthKey: 'credited'},
      }).select('id').single())['id'];

      await _supabase.from('leave_transactions').insert({
        'balance_id': newBalanceId,
        'transaction_type': 'credit',
        'amount': 1.0,
        'reason': 'Initial Monthly CL Credit for $monthKey',
      });
    } else {
      final updatedAccruals = Map<String, String>.from(balance.monthlyAccruals);
      updatedAccruals[monthKey] = 'credited';

      await _supabase.from('leave_balances').update({
        'current_balance': balance.currentBalance + 1.0,
        'accumulated_balance': balance.accumulatedBalance + 1.0,
        'monthly_accruals': updatedAccruals,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', balance.id);

      await _supabase.from('leave_transactions').insert({
        'balance_id': balance.id,
        'transaction_type': 'credit',
        'amount': 1.0,
        'reason': 'Initial Monthly CL Credit for $monthKey',
      });
    }

    // Immediately run eligibility check
    await recalculateMonthlyEligibility(userId, academicYearId, monthKey);
  }

  Future<void> recalculateMonthlyEligibility(String userId, String academicYearId, String monthKey) async {
    final year = int.parse(monthKey.split('-')[0]);
    final month = int.parse(monthKey.split('-')[1]);
    final startOfMonth = DateTime(year, month, 1);
    final endOfMonth = DateTime(year, month + 1, 0);

    // 1. Count Holidays
    final holidays = await _supabase
        .from('calendar')
        .select('id')
        .eq('academic_year_id', academicYearId)
        .eq('type', 'holiday')
        .gte('date', startOfMonth.toIso8601String().split('T')[0])
        .lte('date', endOfMonth.toIso8601String().split('T')[0]);
    final int hCount = (holidays as List).length;

    // 2. Count Approved Leaves
    final leaves = await _supabase
        .from('leave_requests')
        .select('start_date, end_date')
        .eq('user_id', userId)
        .eq('status', 'approved')
        .or('start_date.lte.${endOfMonth.toIso8601String()},end_date.gte.${startOfMonth.toIso8601String()}');
    
    int lCount = 0;
    for (var l in leaves) {
      DateTime s = DateTime.parse(l['start_date']);
      DateTime e = DateTime.parse(l['end_date']);
      // Intersect with month boundaries
      DateTime actualStart = s.isBefore(startOfMonth) ? startOfMonth : s;
      DateTime actualEnd = e.isAfter(endOfMonth) ? endOfMonth : e;
      lCount += actualEnd.difference(actualStart).inDays + 1;
    }

    final bool isEligible = (hCount + lCount) < 4;

    final balance = await getLeaveBalance(userId, academicYearId, 'casual');
    if (balance == null) return;

    final currentStatus = balance.monthlyAccruals[monthKey];
    
    if (!isEligible && currentStatus == 'credited') {
      // Revert the credit
      final updatedAccruals = Map<String, String>.from(balance.monthlyAccruals);
      updatedAccruals[monthKey] = 'restricted';

      await _supabase.from('leave_balances').update({
        'current_balance': balance.currentBalance - 1.0,
        'accumulated_balance': balance.accumulatedBalance - 1.0,
        'monthly_accruals': updatedAccruals,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', balance.id);

      await _supabase.from('leave_transactions').insert({
        'balance_id': balance.id,
        'transaction_type': 'debit',
        'amount': 1.0,
        'reason': 'CL Restricted (Holidays: $hCount, Leaves: $lCount >= 4 rules)',
      });
    } else if (isEligible && currentStatus == 'restricted') {
      // Restore if somehow it became eligible again (e.g. holiday deleted/leave cancelled)
      final updatedAccruals = Map<String, String>.from(balance.monthlyAccruals);
      updatedAccruals[monthKey] = 'credited';

      await _supabase.from('leave_balances').update({
        'current_balance': balance.currentBalance + 1.0,
        'accumulated_balance': balance.accumulatedBalance + 1.0,
        'monthly_accruals': updatedAccruals,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', balance.id);

      await _supabase.from('leave_transactions').insert({
        'balance_id': balance.id,
        'transaction_type': 'credit',
        'amount': 1.0,
        'reason': 'CL Restored (Holidays: $hCount, Leaves: $lCount < 4 rules)',
      });
    }
  }

  Future<double> calculateDailyRate(String userId) async {
    final profile = await _supabase.from('profiles').select('base_salary').eq('id', userId).maybeSingle();
    final double salary = (profile?['base_salary'] as num?)?.toDouble() ?? 0.0;
    return salary / 30.25; // Standard monthly average days
  }

  Future<void> processYearEndCashOut({
    required String userId,
    required String academicYearId,
    required String adminId,
  }) async {
    final balance = await getLeaveBalance(userId, academicYearId, 'casual');
    if (balance == null || balance.currentBalance <= 0) return;

    final dailyRate = await calculateDailyRate(userId);
    final cashOutAmount = balance.currentBalance * dailyRate;

    // 1. Deduct from balance
    await updateBalance(
      userId: userId,
      academicYearId: academicYearId,
      leaveType: 'casual',
      amount: -balance.currentBalance,
      reason: 'Year-End CL Cash-Out (Value: ₹${cashOutAmount.toStringAsFixed(2)})',
      adminId: adminId,
    );

    // 2. Log to a potential 'payroll_adjustments' or handle in next salary
    // For now, we've logged it in leave_transactions as 'debit' with cash_out reason.
  }
}

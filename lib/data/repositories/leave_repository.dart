import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/foundation.dart';
import '../models/leave_model.dart';
import '../models/leave_balance_model.dart';
import '../services/whatsapp_service.dart';
import './audit_log_repository.dart';
import './attendance_repository.dart';
import '../services/notification_service.dart';
import '../models/leave_policy_model.dart';
import 'package:intl/intl.dart';
import '../../core/config/backend_config.dart';

class LeaveRepository {
  final _supabase = Supabase.instance.client;
  List<LeavePolicyModel>? _cachedPolicies;

  Future<String> uploadLeaveDocument(File file) async {
    final fileExt = p.extension(file.path);
    final fileName = '${DateTime.now().millisecondsSinceEpoch}$fileExt';
    final filePath = 'proofs/$fileName';

    await _supabase.storage.from('leave-documents').upload(
          filePath,
          file,
          fileOptions: const FileOptions(cacheControl: '3600', upsert: false),
        );

    // Return the storage path instead of a public URL
    return filePath;
  }

  Future<String> getSignedUrl(String path) async {
    try {
      return await _supabase.storage
          .from('leave-documents')
          .createSignedUrl(path, 3600); // 1 hour expiry
    } catch (e) {
      debugPrint('Error generating signed URL for leave document: $e');
      return '';
    }
  }

  Future<List<LeavePolicyModel>> getLeavePolicies() async {
    if (_cachedPolicies != null) return _cachedPolicies!;
    final res = await _supabase.from('leave_policy_configuration').select().eq('is_active', true);
    _cachedPolicies = (res as List).map((json) => LeavePolicyModel.fromJson(json)).toList();
    return _cachedPolicies!;
  }

  Future<bool> checkDuplicateLeave(String userId, DateTime startDate, DateTime endDate) async {
    final startStr = DateFormat('yyyy-MM-dd').format(startDate);
    final endStr = DateFormat('yyyy-MM-dd').format(endDate);

    final res = await _supabase.from('leave_requests')
        .select('id')
        .eq('user_id', userId)
        .neq('status', 'rejected') // Allow re-applying if rejected
        .filter('start_date', 'lte', endStr)
        .filter('end_date', 'gte', startStr)
        .maybeSingle();
    
    return res != null;
  }

  Future<void> applyForLeave(LeaveRequestModel leave) async {
    // 1. Strict Duplicate Check
    final hasDuplicate = await checkDuplicateLeave(leave.userId, leave.startDate, leave.endDate);
    if (hasDuplicate) {
      throw Exception('Leave already applied for this date range. Please check your leave history.');
    }

    // 2. Policy-driven Validation (Lead Time & Balance)
    final policies = await getLeavePolicies();
    final typeStr = leave.leaveType.toString().split('.').last;
    final policy = policies.firstWhere((p) => p.leaveType == typeStr, orElse: () => throw Exception('Leave policy not found for $typeStr'));
    
    // Rule: Probationary staff cannot apply for Casual Leave
    if (typeStr == 'casual') {
      final hrRes = await _supabase.from('staff_hr_profiles').select('probation_period_months, employment_status').eq('staff_id', leave.userId).maybeSingle();
      if (hrRes != null && hrRes['employment_status'] == 'probation') {
        final profileRes = await _supabase.from('profiles').select('date_of_joining').eq('id', leave.userId).single();
        final joiningDate = DateTime.tryParse(profileRes['date_of_joining'] ?? '');
        if (joiningDate != null) {
          final int probationMonths = ((hrRes['probation_period_months'] ?? 6) as num).toInt();
          final probationEndDate = DateTime(joiningDate.year, joiningDate.month + probationMonths, joiningDate.day);
          if (DateTime.now().isBefore(probationEndDate)) {
             throw Exception('Casual Leave is not available during probation period (ends ${DateFormat('yyyy-MM-dd').format(probationEndDate)}).');
          }
        }
      }
    }

    // 2.a Lead Time Validation
    if (policy.minLeadHours > 0) {
      DateTime leadTimeBasis = leave.startDate;
      
      // For Casual Leave, we calculate lead time based on the actual SHIFT start
      if (typeStr == 'casual') {
        final shift = await AttendanceRepository().resolveActiveShift(leave.userId, leave.startDate);
        if (shift != null && shift['start_time'] != null) {
          final parts = (shift['start_time'] as String).split(':');
          leadTimeBasis = DateTime(
            leave.startDate.year,
            leave.startDate.month,
            leave.startDate.day,
            int.parse(parts[0]),
            int.parse(parts[1]),
            parts.length > 2 ? int.parse(parts[2]) : 0,
          );
        }
      }

      final now = DateTime.now();
      final difference = leadTimeBasis.difference(now);
      
      if (difference.inHours < policy.minLeadHours) {
        String msg;
        if (policy.minLeadHours >= 24) {
          msg = 'Must apply for ${policy.displayName} at least ${policy.minLeadHours ~/ 24} days in advance.';
        } else {
          msg = 'Must apply for ${policy.displayName} at least ${policy.minLeadHours} hours before shift start.';
        }
        throw Exception(msg);
      }
    }

    if (policy.isLimited) {
      final activeYear = await _supabase.from('academic_years').select('id').eq('is_active', true).maybeSingle();
      if (activeYear != null) {
        final balance = await getLeaveBalance(leave.userId, activeYear['id'], typeStr);
        final double currentBalance = balance?.currentBalance ?? 0.0;
        final double requestedDays = leave.isHalfDay ? 0.5 : (leave.endDate.difference(leave.startDate).inDays + 1.0);

        if (currentBalance < requestedDays) {
          throw Exception('Insufficient ${policy.displayName} balance. Available: $currentBalance, Requested: $requestedDays.');
        }
      }
    }

    await _supabase.from('leave_requests').insert(leave.toJson());
    
    // Rule 6: Notifications for leave submission (Push + WhatsApp)
    try {
      await NotificationService().notifyAdmins(
        title: 'New Leave Request',
        message: 'A new leave request has been submitted and requires review.',
        type: 'leave',
      );

      // Rule 6: WhatsApp broadcast to admins (Keeping the repository's broadcast logic for safety)
      await WhatsAppService().broadcastToAdmins(
        message: 'Rule 6 ALERT: A new leave request has been submitted and requires review in the Admin Panel.',
      );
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
        .select('*, profiles!leave_requests_user_id_fkey(full_name)')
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

    if (oldStatus == newStatusStr) {
      // Just update remarks if status didn't change
      await _supabase.from('leave_requests').update({
        'admin_remarks': remarks,
        'reviewed_at': DateTime.now().toIso8601String(),
        'reviewed_by': adminId,
      }).eq('id', leaveId);
      return;
    }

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
      'message': 'Your leave request has been $newStatusStr. Remarks: ${remarks ?? "None"}',
      'type': 'leave',
    });

    try {
      final fullLeave = await _supabase.from('leave_requests')
          .select('*, profiles!leave_requests_user_id_fkey(full_name)')
          .eq('id', leaveId)
          .single();
      await WhatsAppService().sendLeaveNotification(
        staffId: leave['user_id'],
        fromDate: fullLeave['start_date'],
        toDate: fullLeave['end_date'],
        status: newStatusStr.toUpperCase(),
      );
    } catch (e) {
      debugPrint('WhatsApp Leave Alert Error: $e');
    }

    // Feature 11: Deduct from balance if approved and policy is limited
    if (status == LeaveStatus.approved) {
      try {
        final fullLeave = await _supabase.from('leave_requests').select().eq('id', leaveId).single();
        final policies = await getLeavePolicies();
        final policy = policies.firstWhere((p) => p.leaveType == fullLeave['leave_type']);

        if (policy.isLimited) {
          final startDate = DateTime.parse(fullLeave['start_date']);
          final endDate = DateTime.parse(fullLeave['end_date']);
          final bool isHalfDay = fullLeave['is_half_day'] ?? false;
          final days = isHalfDay ? 0.5 : (endDate.difference(startDate).inDays + 1.0);
          
          final activeYear = await _supabase.from('academic_years').select('id').eq('is_active', true).single();
          
          await updateBalance(
            userId: leave['user_id'],
            academicYearId: activeYear['id'],
            leaveType: policy.leaveType,
            amount: -days,
            reason: 'Deduction for approved leave ($leaveId)',
            adminId: adminId,
          );

          // Recalculate monthly eligibility reactively (if accruals enabled)
          if (policy.monthlyAccrualAmount > 0) {
            final monthKey = "${startDate.year}-${startDate.month.toString().padLeft(2, '0')}";
            await recalculateMonthlyEligibility(leave['user_id'], activeYear['id'], monthKey);
          }
        }

        // Rule 6: Synchronize to attendance logs immediately for salary parity
        await AttendanceRepository().syncLeaveToAttendance(
          leave['user_id'],
          DateTime.parse(fullLeave['start_date']),
          DateTime.parse(fullLeave['end_date']),
          fullLeave['leave_type'],
          remarks ?? 'Approved Leave',
          isHalfDay: fullLeave['is_half_day'] ?? false,
        );
      } catch (e) {
        debugPrint('Error deducting leave balance or syncing attendance: $e');
      }
    }

    // Handle balance reversals if an initially APPROVED leave is now being REJECTED or CANCELLED
    if (oldStatus == 'approved' && newStatusStr != 'approved') {
      try {
        final fullLeave = await _supabase.from('leave_requests').select().eq('id', leaveId).single();
        final policies = await getLeavePolicies();
        final policy = policies.firstWhere((p) => p.leaveType == fullLeave['leave_type']);

        if (policy.isLimited && policy.reversalBehavior == 'credit_back') {
          final startDate = DateTime.parse(fullLeave['start_date']);
          final endDate = DateTime.parse(fullLeave['end_date']);
          final bool isHalfDay = fullLeave['is_half_day'] ?? false;
          final days = isHalfDay ? 0.5 : (endDate.difference(startDate).inDays + 1.0);
          
          final activeYear = await _supabase.from('academic_years').select('id').eq('is_active', true).maybeSingle();
          if (activeYear != null) {
            await updateBalance(
              userId: leave['user_id'],
              academicYearId: activeYear['id'],
              leaveType: policy.leaveType,
              amount: days, // Credit back
              reason: 'Reversion due to admin status change from Approved to $newStatusStr ($leaveId)',
              adminId: adminId,
            );
          }
        }

        // Clean up attendance records for this leave
        await _supabase.from('attendance')
            .delete()
            .eq('user_id', leave['user_id'])
            .gte('date', fullLeave['start_date'])
            .lte('date', fullLeave['end_date'])
            .ilike('remarks', '%Approved%Leave%');

      } catch (e) {
        debugPrint('Error reverting leave balance/attendance: $e');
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

    // Fetch leaves before update to get metadata for recalculation and notifications
    final leavesData = await _supabase.from('leave_requests')
        .select('id, user_id, start_date, end_date')
        .inFilter('id', leaveIds);

    await _supabase.from('leave_requests').update({
      'status': newStatusStr,
      'admin_remarks': remarks,
      'reviewed_at': DateTime.now().toIso8601String(),
      'reviewed_by': adminId,
    }).inFilter('id', leaveIds);

    // Rule 6: Notify teachers (Push + WhatsApp) itemized for bulk
    for (var l in leavesData) {
      try {
        await _supabase.from('notifications').insert({
          'user_id': l['user_id'],
          'title': 'Leave Request ${newStatusStr.toUpperCase()}',
          'message': 'Your leave request has been $newStatusStr. Remarks: ${remarks ?? "None"}',
          'type': 'leave',
        });

        await WhatsAppService().sendLeaveNotification(
          staffId: l['user_id'],
          fromDate: l['start_date'],
          toDate: l['end_date'],
          status: newStatusStr.toUpperCase(),
        );
      } catch (e) {
        debugPrint('Bulk Leave Notification Error for user ${l['user_id']}: $e');
      }
    }

    // If approved, handle balance and eligibility
    if (status == LeaveStatus.approved) {
      final activeYear = await _supabase.from('academic_years').select('id').eq('is_active', true).maybeSingle();
      
      for (var l in leavesData) {
        if (activeYear == null) break;
        
        final fullLeave = await _supabase.from('leave_requests').select().eq('id', l['id']).single();
        final policies = await getLeavePolicies();
        final policy = policies.firstWhere((p) => p.leaveType == fullLeave['leave_type']);

        if (policy.isLimited) {
          final startDate = DateTime.parse(fullLeave['start_date']);
          final endDate = DateTime.parse(fullLeave['end_date']);
          final bool isHalfDay = fullLeave['is_half_day'] ?? false;
          final days = isHalfDay ? 0.5 : (endDate.difference(startDate).inDays + 1.0);

          await updateBalance(
            userId: fullLeave['user_id'],
            academicYearId: activeYear['id'],
            leaveType: policy.leaveType,
            amount: -days,
            reason: 'Deduction for approved leave (${fullLeave['id']})',
            adminId: adminId,
          );

          if (policy.monthlyAccrualAmount > 0) {
            final monthKey = "${startDate.year}-${startDate.month.toString().padLeft(2, '0')}";
            await recalculateMonthlyEligibility(l['user_id'], activeYear['id'], monthKey);
          }
        }

        // Sync attendance
        await AttendanceRepository().syncLeaveToAttendance(
          l['user_id'],
          DateTime.parse(fullLeave['start_date']),
          DateTime.parse(fullLeave['end_date']),
          fullLeave['leave_type'],
          fullLeave['reason'],
          isHalfDay: fullLeave['is_half_day'] ?? false,
        );
      }
    }

    await AuditLogRepository().logAction(
      actionType: 'BULK_UPDATE',
      moduleName: 'LEAVE_MANAGEMENT',
      recordId: leaveIds.join(','),
      newValue: {'status': newStatusStr, 'remarks': remarks, 'count': leaveIds.length},
      reason: 'Admin Action: $newStatusStr ${leaveIds.length} leave requests.',
    );
  }

  Future<Map<String, List<String>>> applyBulkLeave({
    required List<String> userIds,
    required LeaveType leaveType,
    required DateTime startDate,
    required DateTime endDate,
    required String reason,
    required String adminId,
    bool isHalfDay = false,
    String? halfDayPeriod,
  }) async {
    final Map<String, List<String>> summary = {
      'successful': [],
      'failed_duplicate': [],
      'failed_insufficient': [],
    };

    final policies = await getLeavePolicies();
    final typeStr = leaveType.toString().split('.').last;
    final policy = policies.firstWhere((p) => p.leaveType == typeStr);
    final double requestedDays = isHalfDay ? 0.5 : (endDate.difference(startDate).inDays + 1.0);
    
    final activeYear = await _supabase.from('academic_years').select('id').eq('is_active', true).maybeSingle();

    for (var userId in userIds) {
      final profile = await _supabase.from('profiles').select('full_name').eq('id', userId).single();
      final String name = profile['full_name'];

      // 1. Duplicate Check
      if (await checkDuplicateLeave(userId, startDate, endDate)) {
        summary['failed_duplicate']!.add(name);
        continue;
      }

      // 2. Balance Check
      if (policy.isLimited && activeYear != null) {
        final balance = await getLeaveBalance(userId, activeYear['id'], typeStr);
        if ((balance?.currentBalance ?? 0.0) < requestedDays) {
          summary['failed_insufficient']!.add(name);
          continue;
        }
      }

      // 3. Apply
      final leaveJson = {
        'user_id': userId,
        'leave_type': typeStr,
        'start_date': startDate.toIso8601String().split('T')[0],
        'end_date': endDate.toIso8601String().split('T')[0],
        'reason': reason,
        'status': 'approved',
        'applied_by_admin': adminId,
        'leave_source': 'ADMIN_CALENDAR',
        'is_admin_applied': true,
        'reviewed_at': DateTime.now().toIso8601String(),
        'reviewed_by': adminId,
        'is_half_day': isHalfDay,
        'half_day_period': isHalfDay ? halfDayPeriod : null,
      };
      
      await _supabase.from('leave_requests').insert(leaveJson);
      summary['successful']!.add(name);

      // Rule 6: Notify teacher (Push + WhatsApp) - Admin Applied
      try {
        await _supabase.from('notifications').insert({
          'user_id': userId,
          'title': 'Leave Applied by Principal',
          'message': 'The Principal has applied for ${leaveType.toString().split('.').last.toUpperCase()} leave on your behalf for ${startDate.toIso8601String().split('T')[0]} to ${endDate.toIso8601String().split('T')[0]}.',
          'type': 'leave',
        });

        await WhatsAppService().sendLeaveNotification(
          staffId: userId,
          fromDate: startDate.toIso8601String().split('T')[0],
          toDate: endDate.toIso8601String().split('T')[0],
          status: 'APPROVED (APPLIED BY PRINCIPAL)',
        );
      } catch (e) {
        debugPrint('Admin Bulk Apply Notification Error for $name ($userId): $e');
      }

      // 4. Sync Balance & Attendance (Already approved)
      if (policy.isLimited && activeYear != null) {
        await updateBalance(
          userId: userId,
          academicYearId: activeYear['id'],
          leaveType: typeStr,
          amount: -requestedDays,
          reason: 'Bulk Admin Leave Application (Calendar)',
          adminId: adminId,
        );
      }
      
      await AttendanceRepository().syncLeaveToAttendance(
        userId,
        startDate,
        endDate,
        typeStr,
        reason,
        isHalfDay: isHalfDay,
      );
    }

    await AuditLogRepository().logAction(
      actionType: 'BULK_APPLY',
      moduleName: 'LEAVE_MANAGEMENT',
      recordId: 'BULK',
      newValue: {
        'successful_count': summary['successful']?.length ?? 0,
        'failed_duplicate_count': summary['failed_duplicate']?.length ?? 0,
        'failed_insufficient_count': summary['failed_insufficient']?.length ?? 0,
        'leave_type': typeStr,
        'is_half_day': isHalfDay,
      },
      reason: 'Admin bulk applied leave from Campus Calendar',
    );

    return summary;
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
    if (BackendConfig.useEdgeLeave) {
      await _checkAndCreditMonthlyCLViaEdge(userId, academicYearId);
      return;
    }

    final now = DateTime.now();
    final monthKey = "${now.year}-${now.month.toString().padLeft(2, '0')}";
    
    final policies = await getLeavePolicies();
    final clPolicy = policies.firstWhere((p) => p.leaveType == 'casual');
    if (clPolicy.monthlyAccrualAmount <= 0) return;

    final balance = await getLeaveBalance(userId, academicYearId, 'casual');
    
    // If current month already has a 'credited' or 'blocked_by_holiday' record, we stop.
    // 'insufficient_work' is transient - we allow re-checking.
    if (balance != null) {
      final status = balance.monthlyAccruals[monthKey];
      if (status == 'credited' || status == 'blocked_by_holiday') return;
    }

    // 1. Holiday Check (Target Month)
    final int hCount = await _countMonthHolidays(monthKey);
    if (hCount >= clPolicy.maxHolidaysForAccrual) {
      await _recordAccrualStatus(userId, academicYearId, monthKey, 'blocked_by_holiday', 
          "Rule 6: Restricted due to ${clPolicy.maxHolidaysForAccrual}+ holidays in $monthKey.");
      return;
    }

    // 2. Worked Days Check (Target Month)
    final double workedDays = await _countWorkedDays(userId, monthKey);
    if (workedDays < 15) {
      // We don't mark as permanently restricted yet, as they might hit 15 days later.
      // But we can update the status to 'insufficient_work' for transparency.
      if (balance == null || balance.monthlyAccruals[monthKey] != 'insufficient_work') {
        await _recordAccrualStatus(userId, academicYearId, monthKey, 'insufficient_work',
            "Rule 6: Pending 15 working days (Current: $workedDays).");
      }
      return;
    }

    // 3. Dual Month Continuity Check (Optional/Existing)
    // We check if the PREVIOUS month was also eligible (Holidays < 4).
    final prevMonth = DateTime(now.year, now.month - 1, 1);
    final prevMonthKey = "${prevMonth.year}-${prevMonth.month.toString().padLeft(2, '0')}";
    final int prevHolidays = await _countMonthHolidays(prevMonthKey);
    
    if (prevHolidays >= clPolicy.maxHolidaysForAccrual) {
      await _recordAccrualStatus(userId, academicYearId, monthKey, 'blocked_by_prev_month',
          "Rule 6: Restricted due to ${clPolicy.maxHolidaysForAccrual}+ holidays in previous month ($prevMonthKey).");
      return;
    }

    // All checks passed!
    final double creditAmount = clPolicy.monthlyAccrualAmount;
    await _recordAccrualStatus(userId, academicYearId, monthKey, 'credited', 
        "Rule 6: Monthly CL credited (Verified: 15+ worked days & < ${clPolicy.maxHolidaysForAccrual} holidays).", 
        amount: creditAmount);
  }

  Future<int> _countMonthHolidays(String monthKey) async {
    final year = int.parse(monthKey.split('-')[0]);
    final month = int.parse(monthKey.split('-')[1]);
    final start = DateTime(year, month, 1);
    final end = DateTime(year, month + 1, 0);

    final holidays = await _supabase
        .from('campus_calendar')
        .select('date, override_by_admin')
        .eq('day_type', 'Holiday')
        .gte('date', start.toIso8601String().split('T')[0])
        .lte('date', end.toIso8601String().split('T')[0]);

    int hCount = 0;
    for (var h in holidays) {
      final hDate = DateTime.parse(h['date']);
      if (hDate.weekday == DateTime.sunday) continue;
      if (h['override_by_admin'] == true) continue;
      hCount++;
    }
    return hCount;
  }

  Future<double> _countWorkedDays(String userId, String monthKey) async {
    final attendance = await _supabase
        .from('attendance')
        .select('status')
        .eq('user_id', userId)
        .like('date', '$monthKey%');

    double worked = 0;
    for (var a in attendance) {
      final status = a['status'];
      if (status == 'present' || status == 'late') {
        worked += 1.0;
      } else if (status == 'half_day') {
        worked += 0.5;
      }
    }
    return worked;
  }

  Future<void> _recordAccrualStatus(String userId, String academicYearId, String monthKey, String status, String reason, {double amount = 0.0}) async {
    final balance = await getLeaveBalance(userId, academicYearId, 'casual');
    
    if (balance == null) {
      final newBalanceId = (await _supabase.from('leave_balances').insert({
        'user_id': userId,
        'academic_year_id': academicYearId,
        'leave_type': 'casual',
        'current_balance': amount,
        'accumulated_balance': amount,
        'monthly_accruals': {monthKey: status},
      }).select('id').single())['id'];

      await _supabase.from('leave_transactions').insert({
        'balance_id': newBalanceId,
        'transaction_type': amount > 0 ? 'credit' : 'debit',
        'amount': amount,
        'reason': reason,
      });
    } else {
      final updatedAccruals = Map<String, String>.from(balance.monthlyAccruals);
      updatedAccruals[monthKey] = status;

      await _supabase.from('leave_balances').update({
        'current_balance': balance.currentBalance + amount,
        'accumulated_balance': balance.accumulatedBalance + amount,
        'monthly_accruals': updatedAccruals,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', balance.id);

      await _supabase.from('leave_transactions').insert({
        'balance_id': balance.id,
        'transaction_type': amount > 0 ? 'credit' : 'debit',
        'amount': amount.abs(),
        'reason': reason,
      });
    }
  }

  // No longer used as eligibility is calculated only at the start/first access of the month
  Future<void> recalculateMonthlyEligibility(String userId, String academicYearId, String monthKey) async {}

  Future<double> calculateDailyRate(String userId) async {
    final profile = await _supabase.from('profiles').select('basic_salary').eq('id', userId).maybeSingle();
    final double salary = (profile?['basic_salary'] as num?)?.toDouble() ?? 0.0;
    return salary / 30.25; // Standard monthly average days
  }

  Future<void> processYearEndCashOut({
    required String userId,
    required String academicYearId,
    required String adminId,
  }) async {
    if (BackendConfig.useEdgeLeave) {
      await _processYearEndCashOutViaEdge(userId, academicYearId, adminId);
      return;
    }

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

  Future<void> deleteLeaveRequest(String leaveId, String adminId) async {
    // 1. Fetch leave record before deletion
    final leaveRes = await _supabase.from('leave_requests').select().eq('id', leaveId).maybeSingle();
    if (leaveRes == null) throw Exception('Leave request not found or already deleted.');
    
    final leave = leaveRes;
    
    // 2. Reversal logic driven by policy
    final policies = await getLeavePolicies();
    final policy = policies.firstWhere((p) => p.leaveType == leave['leave_type']);

    if (leave['status'] == 'approved' && policy.reversalBehavior == 'credit_back' && policy.isLimited) {
      final startDate = DateTime.parse(leave['start_date']);
      final endDate = DateTime.parse(leave['end_date']);
      final bool isHalfDay = leave['is_half_day'] ?? false;
      final days = isHalfDay ? 0.5 : (endDate.difference(startDate).inDays + 1.0);
      
      final activeYear = await _supabase.from('academic_years').select('id').eq('is_active', true).maybeSingle();
      if (activeYear == null) {
        throw Exception('Cannot revert balance: No active academic year found.');
      }

      await updateBalance(
        userId: leave['user_id'],
        academicYearId: activeYear['id'],
        leaveType: policy.leaveType,
        amount: days, // Credit back
        reason: 'Reversion due to leave deletion ($leaveId)',
        adminId: adminId,
      );
    }

    // 3. Delete corresponding attendance records (only those specifically marked as Approved Leave)
    try {
      await _supabase.from('attendance')
          .delete()
          .eq('user_id', leave['user_id'])
          .gte('date', leave['start_date'])
          .lte('date', leave['end_date'])
          .ilike('remarks', '%Approved Leave%');
    } catch (e) {
      // We log but don't stop deletion of the request itself if attendance cleanup fails
      debugPrint('Warning: Could not fully clean up attendance for deleted leave: $e');
    }

    // 4. Delete the leave request and verify
    await _supabase.from('leave_requests').delete().eq('id', leaveId);
    
    // Safety verification: try to fetch again to ensure it's gone
    final verifyDeleted = await _supabase.from('leave_requests').select('id').eq('id', leaveId).maybeSingle();
    if (verifyDeleted != null) {
      throw Exception('Failed to delete leave request. This may be due to database permissions (RLS). Please ensure the DELETE policy is applied.');
    }

    // 5. Audit Log
    await AuditLogRepository().logAction(
      actionType: 'DELETE',
      moduleName: 'LEAVE_MANAGEMENT',
      recordId: leaveId,
      oldValue: leave,
      reason: 'Admin deleted leave request.',
    );
  }

  Future<void> cancelLeaveRequest(String leaveId) async {
    final leave = await _supabase.from('leave_requests').select('status, user_id').eq('id', leaveId).single();
    if (leave['status'] != 'pending') {
      throw Exception('Only pending leave requests can be cancelled.');
    }

    await _supabase.from('leave_requests').update({
      'status': 'cancelled',
      'reviewed_at': DateTime.now().toIso8601String(),
    }).eq('id', leaveId);

    // Audit Log
    await AuditLogRepository().logAction(
      actionType: 'CANCEL',
      moduleName: 'LEAVE_MANAGEMENT',
      recordId: leaveId,
      newValue: {'status': 'cancelled'},
      reason: 'Staff cancelled their own pending leave request.',
    );
  }

  /// Enterprise Backend Calculation (Monthly Accrual + Edge)
  Future<void> _checkAndCreditMonthlyCLViaEdge(String userId, String academicYearId) async {
    try {
      final now = DateTime.now();
      await _supabase.functions.invoke(
        'monthly-leave-accrual',
        body: {
          'user_id': userId,
          'month': now.month,
          'year': now.year,
        },
      ).timeout(BackendConfig.functionTimeout);
    } catch (e) {
      rethrow;
    }
  }

  /// Enterprise Backend Calculation (Year-End Cashout + Edge)
  Future<void> _processYearEndCashOutViaEdge(String userId, String academicYearId, String adminId) async {
    try {
      await _supabase.functions.invoke(
        'year-end-leave-cashout',
        body: {
          'academic_year_id': academicYearId,
          'user_id': userId,
        },
      ).timeout(BackendConfig.functionTimeout);
    } catch (e) {
      rethrow;
    }
  }
}

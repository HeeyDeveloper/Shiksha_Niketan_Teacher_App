import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/constants/app_constants.dart';
import './audit_log_repository.dart';
import './leave_repository.dart';
import '../models/dto/salary_dto.dart';
import '../../core/config/backend_config.dart';

class SalaryRepository {
  final _supabase = Supabase.instance.client;

  Future<void> addDeduction(String userId, double amount, String reason) async {
    final now = DateTime.now();
    final monthYear = DateTime(now.year, now.month, 1);
    
    final activeYear = await _supabase
        .from(DatabaseTables.academicYears)
        .select('id')
        .eq('is_active', true)
        .single();

    final existing = await _supabase
        .from(DatabaseTables.salaries)
        .select()
        .eq('user_id', userId)
        .eq('month_year', monthYear.toIso8601String().split('T')[0])
        .eq('academic_year_id', activeYear['id'])
        .maybeSingle();

    if (existing != null) {
      if (existing['status'] == 'approved') throw Exception('Cannot add deduction to approved salary');
      
      final currentDeductions = (existing['deductions'] as num?)?.toDouble() ?? 0.0;
      final currentNet = (existing['net_salary'] as num?)?.toDouble() ?? 0.0;
      
      await _supabase.from(DatabaseTables.salaries).update({
        'deductions': currentDeductions + amount,
        'net_salary': currentNet - amount,
      }).eq('id', existing['id']);
    } else {
      await _supabase.from(DatabaseTables.salaries).insert({
        'user_id': userId,
        'academic_year_id': activeYear['id'],
        'month_year': monthYear.toIso8601String().split('T')[0],
        'base_salary': 0, 
        'deductions': amount,
        'net_salary': -amount,
        'status': 'pending'
      });
    }

    await AuditLogRepository().logAction(
      actionType: 'INSERT',
      moduleName: 'SALARY_DEDUCTION',
      recordId: userId,
      newValue: {'amount': amount, 'reason': reason},
      reason: reason,
    );
  }

  Future<void> calculateMonthlySalary(String userId, int year, int month) async {
    if (BackendConfig.useEdgeSalary) {
      await _calculateMonthlySalaryViaEdge(userId, year, month);
      return;
    }

    final startOfMonth = DateTime(year, month, 1);
    final endOfMonth = DateTime(year, month + 1, 0);
    final monthYearStr = startOfMonth.toIso8601String().split('T')[0];

    // 1. Fetch Teacher Profile
    final profile = await _supabase.from('profiles').select().eq('id', userId).single();
    
    // Check for approved resignation
    final resignationRes = await _supabase
        .from('resignations')
        .select('last_working_day')
        .eq('user_id', userId)
        .eq('status', 'approved')
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();

    DateTime? lwd;
    if (resignationRes != null) {
      lwd = DateTime.parse(resignationRes['last_working_day']);
    }

    double baseSalary = (profile['basic_salary'] as num?)?.toDouble() ?? 0.0;
    final String salaryType = profile['salary_type'] ?? 'fixed';
    
    final daysInMonth = DateTime(year, month + 1, 0).day;
    int payableDaysInMonth = daysInMonth;

    // Prorate if resigned mid-month OR if calculation month is after LWD
    if (lwd != null) {
      if (lwd.isBefore(startOfMonth)) {
        payableDaysInMonth = 0;
      } else if (lwd.isBefore(endOfMonth)) {
        payableDaysInMonth = lwd.day;
      }
      
      if (payableDaysInMonth < daysInMonth && salaryType == 'fixed') {
        baseSalary = (baseSalary / daysInMonth) * payableDaysInMonth;
      }
    }

    final double latePenalty = (profile['late_penalty_amount'] as num?)?.toDouble() ?? 50.0;
    final activeYear = await _supabase.from('academic_years').select('id').eq('is_active', true).maybeSingle();

    final policies = await LeaveRepository().getLeavePolicies();
    final clPolicy = policies.firstWhere((p) => p.leaveType == 'casual', orElse: () => throw Exception('CL policy not found'));
    double? clBalance;
    if (activeYear != null) {
      final b = await LeaveRepository().getLeaveBalance(userId, activeYear['id'], 'casual');
      clBalance = b?.currentBalance;
    }

    // 2b. Fetch Holidays for the month (Manual + Events)
    final calHolidays = await _supabase
        .from('campus_calendar')
        .select('date')
        .eq('day_type', 'Holiday')
        .gte('date', monthYearStr)
        .lte('date', endOfMonth.toIso8601String().split('T')[0]);

    final eventHolidays = await _supabase
        .from('campus_events')
        .select('start_date, end_date')
        .eq('is_holiday', true)
        .lte('start_date', endOfMonth.toIso8601String().split('T')[0])
        .gte('end_date', monthYearStr);

    // Consolidate both into a single list of date strings
    final Set<String> holidayDatesSet = {
      ...calHolidays.map((h) => h['date'] as String),
    };

    for (var event in eventHolidays) {
      final start = DateTime.parse(event['start_date'] as String);
      final end = DateTime.parse(event['end_date'] as String);
      for (var d = start; d.isBefore(end.add(const Duration(days: 1))); d = d.add(const Duration(days: 1))) {
        final dStr = d.toIso8601String().split('T')[0];
        // Ensure it overlaps with the current month
        if (dStr.compareTo(monthYearStr) >= 0 && dStr.compareTo(endOfMonth.toIso8601String().split('T')[0]) <= 0) {
          holidayDatesSet.add(dStr);
        }
      }
    }
    final holidayDates = holidayDatesSet.toList();
    
    final attendance = await _supabase
        .from('attendance')
        .select()
        .eq('user_id', userId)
        .gte('date', monthYearStr)
        .lte('date', endOfMonth.toIso8601String().split('T')[0]);

    int presentDays = 0;
    int lateDays = 0;
    int halfDays = 0;
    int absentDays = 0;
    int sandwichDays = 0;
    int phoneViolations = 0;
    double totalWorkedHours = 0;

    for (var rec in attendance) {
      final status = rec['status'];
      final String? leaveType = rec['leave_type'];
      
      // Determine if this leave is paid based on policy
      bool isPaidLeave = false;
      if (leaveType != null) {
        final policy = policies.firstWhere((p) => p.leaveType == leaveType, orElse: () => policies.firstWhere((p) => p.leaveType == 'other'));
        isPaidLeave = policy.salaryDeductionRule == 'paid';
      }

      if (status == 'present') {
        presentDays++;
      } else if (status == 'late') {
        lateDays++;
      } else if (status == 'half_day') {
        if (isPaidLeave) {
          presentDays++; // Half-day worked + Half-day Policy-Paid = Full day paid
        } else if (clPolicy.isLimited && clBalance != null && clBalance >= 0.5 && activeYear != null) {
          // Auto-CL fallback for half-day
          await LeaveRepository().updateBalance(
            userId: userId,
            academicYearId: activeYear['id'],
            leaveType: 'casual',
            amount: -0.5,
            reason: 'Auto-CL applied for half-day on ${rec['date']}',
          );
          // Mark attendance record so we don't re-deduct
          await _supabase.from('attendance').update({
            'leave_type': 'casual',
            'remarks': (rec['remarks'] ?? '') + ' (Auto-CL Applied)',
          }).eq('id', rec['id']);
          
          clBalance -= 0.5;
          presentDays++; // Treat as paid
        } else {
          halfDays++;
        }
      } else if (status == 'absent') {
        if (isPaidLeave) {
          presentDays++; // Full day Policy-Paid = Full day paid
        } else {
          absentDays++;
          if (rec['is_sandwich_applied'] == true) sandwichDays++;
        }
      }
      
      if (rec['has_movement_violation'] == true) phoneViolations++;
      totalWorkedHours += (rec['worked_hours'] as num?)?.toDouble() ?? 0.0;
    }

    // 3. Calculation logic 
    double calculatedBase = 0;
    double absentDeductions = 0;
    
    // perDayRate uses the daysInMonth declared at the beginning of the function
    final double perDayRate = ((profile['basic_salary'] as num?)?.toDouble() ?? 0.0) / daysInMonth;

    if (salaryType == 'fixed') {
      calculatedBase = baseSalary; // Already prorated at step 1 if LWD exists
      // Rule: 3 Lates = 1 Absent Day.
      absentDeductions = (absentDays + (halfDays * 0.5) + (lateDays ~/ 3)) * (baseSalary / (payableDaysInMonth > 0 ? payableDaysInMonth : 1));
    } else if (salaryType == 'per_day') {
      calculatedBase = baseSalary * (presentDays + lateDays + (halfDays * 0.5));
    } else if (salaryType == 'per_hour') {
      calculatedBase = baseSalary * totalWorkedHours;
    }

    double lateDeductions = (lateDays % 3) * latePenalty;
    double phoneDeductions = phoneViolations * 50.0; // Rule 6 Default

    // 3b. Holiday Eligibility Deduction (Staff < 365 days service)
    double holidayIneligibilityDeductions = 0;
    int ineligibleHolidayCount = 0;
    final joiningDateStr = profile['date_of_joining'];
    if (joiningDateStr != null && salaryType == 'fixed') {
      final joiningDate = DateTime.parse(joiningDateStr.contains('T') ? joiningDateStr : '${joiningDateStr}T00:00:00');
      for (var hDateStr in holidayDates) {
        final hDate = DateTime.parse(hDateStr.contains('T') ? hDateStr : '${hDateStr}T00:00:00');
        // Sundays are always paid, regardless of the 365-day rule.
        if (hDate.weekday == DateTime.sunday) {
          continue;
        }
        
        if (hDate.difference(joiningDate).inDays < 365) {
          ineligibleHolidayCount++;
          holidayIneligibilityDeductions += perDayRate;
        }
      }
    }

    double totalDeductions = lateDeductions + absentDeductions + phoneDeductions + holidayIneligibilityDeductions;
    double netSalary = calculatedBase - totalDeductions;

    // 4. Fetch existing adjustments (from appeals) to preserve them
    final existingSalary = await _supabase.from('salaries')
        .select('adjustment_amount, adjustment_remarks')
        .eq('user_id', userId)
        .eq('month_year', monthYearStr)
        .maybeSingle();
    
    final double adjustment = (existingSalary?['adjustment_amount'] as num?)?.toDouble() ?? 0.0;
    final String? adjRemarks = existingSalary?['adjustment_remarks'];

    double finalNet = netSalary + adjustment;

    // 5. Update or Insert Salary Record
    
    await _supabase.from('salaries').upsert({
      'user_id': userId,
      'academic_year_id': activeYear?['id'],
      'month_year': monthYearStr,
      'base_salary': calculatedBase,
      'deductions': totalDeductions,
      'adjustment_amount': adjustment,
      'adjustment_remarks': adjRemarks,
      'net_salary': finalNet,
      'status': 'pending',
      'metadata': {
        'present_days': presentDays,
        'late_days': lateDays,
        'half_days': halfDays,
        'absent_days': absentDays,
        'sandwich_days': sandwichDays,
        'phone_violations': phoneViolations,
        'total_hours': totalWorkedHours,
        'late_penalty_applied': lateDeductions,
        'phone_penalty_applied': phoneDeductions,
        'absent_deductions_applied': absentDeductions,
        'holiday_ineligibility_deductions': holidayIneligibilityDeductions,
        'ineligible_holiday_count': ineligibleHolidayCount,
      }
    }, onConflict: 'user_id, academic_year_id, month_year');

    // Rule 6: Audit Log
    await AuditLogRepository().logAction(
      actionType: 'CALCULATE',
      moduleName: 'SALARY_SYSTEM',
      recordId: userId,
      reason: 'Automated Rule 6 payroll calculation for $monthYearStr',
      newValue: {'net_salary': netSalary, 'absent_days': absentDays},
    );
  }

  Future<void> saveSalaryDraft({
    required String userId,
    required String monthYearStr,
    required double baseSalary,
    required double bonus,
    required double miscellaneous,
    required double advanceRecovery,
    required double netSalary,
    required double totalDeductions,
    List<Map<String, dynamic>>? earnings,
    List<Map<String, dynamic>>? deductions,
  }) async {
    final existing = await _supabase.from('salaries')
        .select('metadata')
        .eq('user_id', userId)
        .eq('month_year', monthYearStr)
        .maybeSingle();

    final metaObj = existing?['metadata'];
    final Map<String, dynamic> metadata = metaObj is Map 
        ? Map<String, dynamic>.from(metaObj) 
        : {};

    metadata['draft_bonus'] = bonus;
    metadata['draft_misc'] = miscellaneous;
    metadata['draft_advance_recovery'] = advanceRecovery;
    if (earnings != null) metadata['draft_earnings_list'] = earnings;
    if (deductions != null) metadata['draft_deductions_list'] = deductions;

    await _supabase.from('salaries').update({
      'base_salary': baseSalary,
      'bonus': bonus,
      'deductions': totalDeductions,
      'net_salary': netSalary,
      'metadata': metadata,
    }).eq('user_id', userId).eq('month_year', monthYearStr);

    await AuditLogRepository().logAction(
      actionType: 'DRAFT_SAVE',
      moduleName: 'SALARY_SYSTEM',
      recordId: userId,
      reason: 'Admin saved salary draft for $monthYearStr',
      newValue: {'net_salary': netSalary, 'draft_metadata': metadata},
    );
  }

  Future<void> approveSalary(String salaryId) async {
    await _supabase.from('salaries').update({
      'status': 'approved',
      'approved_at': DateTime.now().toIso8601String(),
    }).eq('id', salaryId);

    // Log Approval
    await AuditLogRepository().logAction(
      actionType: 'APPROVE',
      moduleName: 'SALARY_SYSTEM',
      recordId: salaryId,
      reason: 'Admin Approved Monthly Salary',
    );
  }

  Future<void> processYearEndCLCashOut({
    required String academicYearId,
    required String adminId,
  }) async {
    // 1. Fetch all casual leave balances for the year
    final balances = await _supabase
        .from('leave_balances')
        .select('*, profiles(full_name, basic_salary)')
        .eq('academic_year_id', academicYearId)
        .eq('leave_type', 'casual');

    final List<Map<String, dynamic>> transactionInserts = [];
    final List<Map<String, dynamic>> balanceUpdates = [];
    final List<Map<String, dynamic>> auditLogs = [];

    for (var bal in balances) {
      final double accumulatedCount = (bal['accumulated_balance'] as num?)?.toDouble() ?? 0.0;
      if (accumulatedCount <= 0) continue;

      final profile = bal['profiles'];
      if (profile == null) continue;
      
      final double baseSalary = (profile['basic_salary'] as num?)?.toDouble() ?? 0.0;
      final double perDayRate = baseSalary / 30; 
      final double cashOutValue = accumulatedCount * perDayRate;

      // Prepare Transaction record
      transactionInserts.add({
        'balance_id': bal['id'],
        'transaction_type': 'cash_out',
        'amount': accumulatedCount,
        'reason': 'Year-end CL Cash-out: ${accumulatedCount.toStringAsFixed(1)} days @ ₹${perDayRate.toStringAsFixed(2)}/day',
        'admin_id': adminId,
      });

      // Prepare Balance update (Reset usable balance)
      balanceUpdates.add({
        'id': bal['id'],
        'current_balance': 0,
        'updated_at': DateTime.now().toIso8601String(),
      });

      // Prepare Audit Log data
      auditLogs.add({
        'user_id': bal['user_id'],
        'action_type': 'YEAR_END_CASH_OUT',
        'module_name': 'LEAVE_SYSTEM',
        'record_id': bal['user_id'],
        'new_value': {'cash_out_value': cashOutValue, 'days': accumulatedCount},
        'reason': 'Processed year-end CL cash-out for ${profile['full_name']}',
      });
    }

    // 2. Execute writes in batches
    if (transactionInserts.isNotEmpty) {
      await _supabase.from('leave_transactions').insert(transactionInserts);
    }
    
    if (balanceUpdates.isNotEmpty) {
      // Use upsert for bulk update by ID
      await _supabase.from('leave_balances').upsert(balanceUpdates);
    }

    if (auditLogs.isNotEmpty) {
      await _supabase.from('audit_logs').insert(auditLogs);
    }
  }

  // --- Enterprise Refactor: Decoupled Data Access Methods ---

  Future<Map<String, dynamic>> fetchRawProfile(String userId) async {
    return await _supabase.from('profiles').select().eq('id', userId).single();
  }

  Future<Map<String, dynamic>?> fetchRawResignation(String userId) async {
    return await _supabase
        .from('resignations')
        .select('last_working_day, status')
        .eq('user_id', userId)
        .eq('status', 'approved')
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();
  }

  Future<Map<String, dynamic>?> fetchActiveAcademicYear() async {
    return await _supabase.from('academic_years').select('id').eq('is_active', true).maybeSingle();
  }

  Future<List<String>> fetchHolidaysInRange({required String start, required String end}) async {
    final calHolidays = await _supabase
        .from('campus_calendar')
        .select('date')
        .eq('day_type', 'Holiday')
        .gte('date', start)
        .lte('date', end);

    final eventHolidays = await _supabase
        .from('campus_events')
        .select('start_date, end_date')
        .eq('is_holiday', true)
        .lte('start_date', end)
        .gte('end_date', start);

    final Set<String> holidayDatesSet = {
      ...calHolidays.map((h) => h['date'] as String),
    };

    for (var event in eventHolidays) {
      final startDate = DateTime.parse(event['start_date'] as String);
      final endDate = DateTime.parse(event['end_date'] as String);
      for (var d = startDate; d.isBefore(endDate.add(const Duration(days: 1))); d = d.add(const Duration(days: 1))) {
        final dStr = d.toIso8601String().split('T')[0];
        if (dStr.compareTo(start) >= 0 && dStr.compareTo(end) <= 0) {
          holidayDatesSet.add(dStr);
        }
      }
    }
    return holidayDatesSet.toList();
  }

  Future<List<Map<String, dynamic>>> fetchAttendanceRecords({
    required String userId,
    required String start,
    required String end,
  }) async {
    final response = await _supabase
        .from('attendance')
        .select()
        .eq('user_id', userId)
        .gte('date', start)
        .lte('date', end);
    return List<Map<String, dynamic>>.from(response);
  }

  Future<void> markAttendanceAsPaid(String attendanceId, String leaveType) async {
    await _supabase.from('attendance').update({
      'leave_type': leaveType,
      'remarks': 'Auto-CL Applied (System)',
    }).eq('id', attendanceId);
  }

  Future<SalaryDto?> fetchSalaryRecord(String userId, String monthYear) async {
    final response = await _supabase.from('salaries')
        .select()
        .eq('user_id', userId)
        .eq('month_year', monthYear)
        .maybeSingle();
    
    if (response == null) return null;
    return SalaryDto.fromSupabase(response);
  }

  Future<void> saveSalaryRecord(SalaryDto dto) async {
    await _supabase.from('salaries').upsert(
      dto.toSupabase(), 
      onConflict: 'user_id, academic_year_id, month_year'
    );
  }

  /// Enterprise Backend Calculation (Rule 6 + Edge)
  Future<void> _calculateMonthlySalaryViaEdge(String userId, int year, int month) async {
    try {
      await _supabase.functions.invoke(
        'enterprise-salary-gen',
        body: {
          'user_id': userId,
          'month': month,
          'year': year,
          'force_refresh': true,
        },
      ).timeout(BackendConfig.functionTimeout);
    } catch (e) {
      // Fallback or rethrow based on policy
      // For now, rethrow to ensure visibility of failure during rollout
      rethrow;
    }
  }
}

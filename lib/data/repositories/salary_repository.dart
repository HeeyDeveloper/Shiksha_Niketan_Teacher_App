import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/constants/app_constants.dart';
import '../services/whatsapp_service.dart';
import './audit_log_repository.dart';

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

    await _supabase.from(DatabaseTables.auditLogs).insert({
      'user_id': userId,
      'action_type': 'INSERT',
      'module_name': 'SALARY_DEDUCTION',
      'record_id': userId,
      'new_value': {'amount': amount, 'reason': reason},
      'reason': reason,
    });
  }

  Future<void> calculateMonthlySalary(String userId, int year, int month) async {
    final startOfMonth = DateTime(year, month, 1);
    final endOfMonth = DateTime(year, month + 1, 0);
    final monthYearStr = startOfMonth.toIso8601String().split('T')[0];

    // 1. Fetch Teacher Profile
    final profile = await _supabase.from('profiles').select().eq('id', userId).single();
    final double baseSalary = (profile['base_salary'] as num?)?.toDouble() ?? 0.0;
    final String salaryType = profile['salary_type'] ?? 'fixed';
    final double latePenalty = (profile['late_penalty_amount'] as num?)?.toDouble() ?? 50.0;

    // 2. Fetch Attendance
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
      if (status == 'present') presentDays++;
      if (status == 'late') lateDays++;
      if (status == 'half-day') halfDays++;
      if (status == 'absent') {
        absentDays++;
        if (rec['is_sandwich_applied'] == true) sandwichDays++;
      }
      if (rec['has_movement_violation'] == true) phoneViolations++;
      totalWorkedHours += (rec['worked_hours'] as num?)?.toDouble() ?? 0.0;
    }

    // 3. Calculation logic (Refined for Rule 6)
    double calculatedBase = 0;
    double absentDeductions = 0;
    
    final daysInMonth = DateTime(year, month + 1, 0).day;
    final double perDayRate = baseSalary / daysInMonth;

    if (salaryType == 'fixed') {
      calculatedBase = baseSalary;
      // Subtract for every absent day (including unauthorized and sandwich rule)
      absentDeductions = (absentDays + (halfDays * 0.5)) * perDayRate;
    } else if (salaryType == 'per_day') {
      calculatedBase = baseSalary * (presentDays + lateDays + (halfDays * 0.5));
    } else if (salaryType == 'per_hour') {
      calculatedBase = baseSalary * totalWorkedHours;
    }

    double lateDeductions = lateDays * latePenalty;
    double phoneDeductions = phoneViolations * 50.0; // Rule 6 Default
    double totalDeductions = lateDeductions + absentDeductions + phoneDeductions;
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
    final activeYear = await _supabase.from('academic_years').select('id').eq('is_active', true).single();
    
    await _supabase.from('salaries').upsert({
      'user_id': userId,
      'academic_year_id': activeYear['id'],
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
      }
    }, onConflict: 'user_id, academic_year_id, month_year');

    // Rule 6: WhatsApp Notification for monthly summary
    await WhatsAppService().sendNotification(
      userId: userId,
      message: 'Rule 6 PAYROLL: Your salary for $month/$year has been calculated. Net: ₹${finalNet.toStringAsFixed(2)}. Total Absences: $absentDays. (See app for breakdown)',
    );

    // Rule 6: Audit Log
    await AuditLogRepository().logAction(
      actionType: 'CALCULATE',
      moduleName: 'SALARY_SYSTEM',
      recordId: userId,
      reason: 'Automated Rule 6 payroll calculation for $monthYearStr',
      newValue: {'net_salary': netSalary, 'absent_days': absentDays},
    );
  }

  Future<void> approveSalary(String salaryId) async {
    await _supabase.from('salaries').update({
      'status': 'approved',
      'approved_at': DateTime.now().toIso8601String(),
    }).eq('id', salaryId);

    // Log Approval
    await _supabase.from('audit_logs').insert({
      'action_type': 'APPROVE',
      'module_name': 'SALARY_SYSTEM',
      'record_id': salaryId,
      'reason': 'Admin Approved Monthly Salary',
    });
  }

  Future<void> processYearEndCLCashOut({
    required String academicYearId,
    required String adminId,
  }) async {
    // 1. Fetch all casual leave balances for the year
    final balances = await _supabase
        .from('leave_balances')
        .select('*, profiles(full_name, base_salary)')
        .eq('academic_year_id', academicYearId)
        .eq('leave_type', 'casual');

    for (var bal in balances) {
      final double accumulatedCount = (bal['accumulated_balance'] as num?)?.toDouble() ?? 0.0;
      if (accumulatedCount <= 0) continue;

      final profile = bal['profiles'];
      final double baseSalary = (profile['base_salary'] as num?)?.toDouble() ?? 0.0;
      
      // per-day formula (assuming 30 days for cash-out rate or similar logic)
      final double perDayRate = baseSalary / 30; 
      final double cashOutValue = accumulatedCount * perDayRate;

      // 2. Log Transaction
      await _supabase.from('leave_transactions').insert({
        'balance_id': bal['id'],
        'transaction_type': 'cash_out',
        'amount': accumulatedCount,
        'reason': 'Year-end CL Cash-out: ${accumulatedCount.toStringAsFixed(1)} days @ ₹${perDayRate.toStringAsFixed(2)}/day',
        'admin_id': adminId,
      });

      // 3. Reset usable balance (optional but common for new year)
      await _supabase.from('leave_balances').update({
        'current_balance': 0,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', bal['id']);

      // 4. Update Audit Log
      await AuditLogRepository().logAction(
        actionType: 'YEAR_END_CASH_OUT',
        moduleName: 'LEAVE_SYSTEM',
        recordId: bal['user_id'],
        newValue: {'cash_out_value': cashOutValue, 'days': accumulatedCount},
        reason: 'Processed year-end CL cash-out for ${profile['full_name']}',
      );
    }
  }
}

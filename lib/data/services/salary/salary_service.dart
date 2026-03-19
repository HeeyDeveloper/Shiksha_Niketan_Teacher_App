import '../../../core/utils/result.dart';
import '../../models/domain/salary_domain.dart';
import '../../mappers/salary_mapper.dart';
import '../../repositories/attendance_repository.dart';
import '../../repositories/salary_repository.dart';
import '../../repositories/leave_repository.dart';
import '../../repositories/audit_log_repository.dart';
import './salary_calculator.dart';
import './penalty_engine.dart';
import './eligibility_engine.dart';

class SalaryService {
  final SalaryRepository _salaryRepo;
  final LeaveRepository _leaveRepo;
  final AuditLogRepository _auditRepo;
  final SalaryCalculator _calculator;
  final PenaltyEngine _penalty;
  final EligibilityEngine _eligibility;

  SalaryService({
    required SalaryRepository salaryRepo,
    required AttendanceRepository attendanceRepo,
    required LeaveRepository leaveRepo,
    required AuditLogRepository auditRepo,
    required SalaryCalculator calculator,
    required PenaltyEngine penalty,
    required EligibilityEngine eligibility,
  })  : _salaryRepo = salaryRepo,
        _leaveRepo = leaveRepo,
        _auditRepo = auditRepo,
        _calculator = calculator,
        _penalty = penalty,
        _eligibility = eligibility;

  Future<Result<SalaryRecord>> generateMonthlySalary(String userId, int year, int month) async {
    try {
      final startOfMonth = DateTime(year, month, 1);
      final endOfMonth = DateTime(year, month + 1, 0);
      final monthYearStr = startOfMonth.toIso8601String().split('T')[0];
      final daysInMonth = endOfMonth.day;

      // 1. Fetch Dependencies via Repositories
      final profile = await _salaryRepo.fetchRawProfile(userId);
      final resignation = await _salaryRepo.fetchRawResignation(userId);
      
      // Determine LWD if any
      DateTime? lwd;
      if (resignation != null && resignation['status'] == 'approved') {
        lwd = DateTime.parse(resignation['last_working_day']);
      }

      final double basicSalary = (profile['basic_salary'] as num?)?.toDouble() ?? 0.0;
      final String salaryType = profile['salary_type'] ?? 'fixed';
      final String? joiningDateStr = profile['date_of_joining'];
      final DateTime? joiningDate = joiningDateStr != null 
          ? DateTime.parse(joiningDateStr.contains('T') ? joiningDateStr : '${joiningDateStr}T00:00:00')
          : null;

      // 2. Base Salary Calculation (Prorating)
      final calculatedBase = _calculator.calculateProratedBase(
        basicSalary: basicSalary,
        salaryType: salaryType,
        daysInMonth: daysInMonth,
        startOfMonth: startOfMonth,
        endOfMonth: endOfMonth,
        dateOfJoining: joiningDate,
        lastWorkingDay: lwd,
      );

      final int payableDays = _calculator.calculatePayableDays(
        daysInMonth: daysInMonth,
        startOfMonth: startOfMonth,
        endOfMonth: endOfMonth,
        dateOfJoining: joiningDate,
        lastWorkingDay: lwd,
      );

      // 3. Attendance & Leave Analysis
      final policies = await _leaveRepo.getLeavePolicies();
      final activeYear = await _salaryRepo.fetchActiveAcademicYear();
      
      final holidays = await _salaryRepo.fetchHolidaysInRange(
        start: monthYearStr,
        end: endOfMonth.toIso8601String().split('T')[0],
      );

      final attendanceData = await _salaryRepo.fetchAttendanceRecords(
        userId: userId,
        start: monthYearStr,
        end: endOfMonth.toIso8601String().split('T')[0],
      );

      // Calculate Balance (for auto-CL if needed)
      double? clBalance;
      if (activeYear != null) {
        final b = await _leaveRepo.getLeaveBalance(userId, activeYear['id'], 'casual');
        clBalance = b?.currentBalance;
      }

      int presentDays = 0;
      int lateDays = 0;
      int halfDays = 0;
      int absentDays = 0;
      int sandwichDays = 0;
      int phoneViolations = 0;
      double totalWorkedHours = 0;

      for (var rec in attendanceData) {
        final status = rec['status'];
        final String? leaveType = rec['leave_type'];
        
        bool isPaidLeave = false;
        if (leaveType != null) {
          final policy = policies.firstWhere(
            (p) => p.leaveType == leaveType, 
            orElse: () => policies.firstWhere((p) => p.leaveType == 'other'),
          );
          isPaidLeave = policy.salaryDeductionRule == 'paid';
        }

        if (status == 'present') {
          presentDays++;
        } else if (status == 'late') {
          lateDays++;
        } else if (status == 'half_day') {
          if (isPaidLeave) {
            presentDays++;
          } else if (clBalance != null && clBalance >= 0.5 && activeYear != null) {
            // Business Rule: Auto-CL for half-day
            await _leaveRepo.updateBalance(
              userId: userId,
              academicYearId: activeYear['id'],
              leaveType: 'casual',
              amount: -0.5,
              reason: 'Auto-CL applied for half-day on ${rec['date']}',
            );
            await _salaryRepo.markAttendanceAsPaid(rec['id'], 'casual');
            clBalance -= 0.5;
            presentDays++;
          } else {
            halfDays++;
          }
        } else if (status == 'absent') {
          if (isPaidLeave) {
            presentDays++;
          } else {
            absentDays++;
            if (rec['is_sandwich_applied'] == true) sandwichDays++;
          }
        }
        
        if (rec['has_movement_violation'] == true) phoneViolations++;
        totalWorkedHours += (rec['worked_hours'] as num?)?.toDouble() ?? 0.0;
      }

      // 4. Deduction Calculation (Penalty Engine)
      final perDayRate = (basicSalary / daysInMonth);
      final double latePenaltyAmount = (profile['late_penalty_amount'] as num?)?.toDouble() ?? 50.0;

      final absentDeductions = _penalty.calculateAbsentDeductions(
        absentDays: absentDays,
        halfDays: halfDays.toDouble(),
        perDayRate: salaryType == 'fixed' ? (calculatedBase / (payableDays > 0 ? payableDays : 1)) : perDayRate,
      );

      final lateDeductions = _penalty.calculateLateDeductions(
        lateDays: lateDays,
        perDayRate: salaryType == 'fixed' ? (calculatedBase / (payableDays > 0 ? payableDays : 1)) : perDayRate,
        latePenaltyAmount: latePenaltyAmount,
        salaryType: salaryType,
      );

      final phoneDeductions = _penalty.calculatePhoneDeductions(phoneViolations);

      final holidayDeductions = _eligibility.calculateHolidayIneligibilityDeductions(
        holidayDates: holidays,
        joiningDate: joiningDate,
        perDayRate: perDayRate,
      );

      final ineligibleHolidayCount = _eligibility.countIneligibleHolidays(
        holidayDates: holidays,
        joiningDate: joiningDate,
      );

      final totalDeductions = absentDeductions + lateDeductions + phoneDeductions + holidayDeductions;
      
      // 5. Adjustments & Net Salary
      final existingSalary = await _salaryRepo.fetchSalaryRecord(userId, monthYearStr);
      final double adjustment = existingSalary?.adjustments ?? 0.0;
      final String? adjRemarks = existingSalary?.metadata['adjustment_remarks'];

      final netSalary = calculatedBase - totalDeductions + adjustment;

      // 6. Map to Domain and Save via DTO
      final record = SalaryRecord(
        userId: userId,
        basicSalary: basicSalary,
        calculatedBase: calculatedBase,
        deductions: totalDeductions,
        netSalary: netSalary,
        monthYear: monthYearStr,
        status: SalaryStatus.pending,
        metrics: SalaryMetrics(
          daysInMonth: daysInMonth,
          payableDays: payableDays,
          presentDays: presentDays,
          lateDays: lateDays,
          halfDays: halfDays,
          absentDays: absentDays,
          sandwichDays: sandwichDays,
          phoneViolations: phoneViolations,
          totalWorkedHours: totalWorkedHours,
          isEligibleForHolidayPay: holidayDeductions == 0,
          ineligibleHolidayCount: ineligibleHolidayCount,
        ),
      );

      final dto = SalaryMapper.toDto(record, academicYearId: activeYear?['id']);
      // Add existing adjustment info to metadata if needed
      if (adjRemarks != null) {
        dto.metadata['adjustment_remarks'] = adjRemarks;
      }
      dto.metadata['late_penalty_applied'] = lateDeductions;
      dto.metadata['phone_penalty_applied'] = phoneDeductions;
      dto.metadata['absent_deductions_applied'] = absentDeductions;
      dto.metadata['holiday_ineligibility_deductions'] = holidayDeductions;

      await _salaryRepo.saveSalaryRecord(dto);

      // 7. Audit Logging
      await _auditRepo.logAction(
        actionType: 'CALCULATE',
        moduleName: 'SALARY_SYSTEM',
        recordId: userId,
        reason: 'Clean Architecture logic for $monthYearStr',
        newValue: {'net_salary': netSalary, 'absent_days': absentDays},
      );

      return Success(record);
    } catch (e, stack) {
      return Failure('Failed to generate salary: $e', error: e, stackTrace: stack);
    }
  }

  Future<Result<void>> approveSalary(String salaryId) async {
    try {
      await _salaryRepo.approveSalary(salaryId);
      return Success(null);
    } catch (e) {
      return Failure('Failed to approve salary: $e');
    }
  }

  Future<Result<void>> saveSalaryDraft({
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
    try {
      await _salaryRepo.saveSalaryDraft(
        userId: userId,
        monthYearStr: monthYearStr,
        baseSalary: baseSalary,
        bonus: bonus,
        miscellaneous: miscellaneous,
        advanceRecovery: advanceRecovery,
        netSalary: netSalary,
        totalDeductions: totalDeductions,
        earnings: earnings,
        deductions: deductions,
      );
      return Success(null);
    } catch (e) {
      return Failure('Failed to save draft: $e');
    }
  }
}

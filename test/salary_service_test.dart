import 'package:flutter_test/flutter_test.dart';
import 'package:shiksha_niketan/data/services/salary/salary_service.dart';
import 'package:shiksha_niketan/data/services/salary/salary_calculator.dart';
import 'package:shiksha_niketan/data/services/salary/penalty_engine.dart';
import 'package:shiksha_niketan/data/services/salary/eligibility_engine.dart';
import 'package:shiksha_niketan/data/models/leave_policy_model.dart';
import 'salary_mocks.dart';

void main() {
  late SalaryService service;
  late FakeSalaryRepository salaryRepo;
  late FakeAttendanceRepository attendanceRepo;
  late FakeLeaveRepository leaveRepo;
  late FakeAuditLogRepository auditRepo;

  setUp(() {
    salaryRepo = FakeSalaryRepository();
    attendanceRepo = FakeAttendanceRepository();
    leaveRepo = FakeLeaveRepository();
    auditRepo = FakeAuditLogRepository();

    service = SalaryService(
      salaryRepo: salaryRepo,
      attendanceRepo: attendanceRepo,
      leaveRepo: leaveRepo,
      auditRepo: auditRepo,
      calculator: SalaryCalculator(),
      penalty: PenaltyEngine(),
      eligibility: EligibilityEngine(),
    );
  });

  test('Full Salary Generation - Success Flow', () async {
    // 1. Setup Mock Data
    salaryRepo.profileData = {
      'id': 'user-123',
      'full_name': 'John Doe',
      'basic_salary': 31000.0,
      'salary_type': 'fixed',
      'late_penalty_amount': 50.0,
      'date_of_joining': '2023-01-01',
    };
    salaryRepo.activeYearData = {'id': 'year-2024'};
    salaryRepo.holidays = []; // Zero holidays for simplicity
    salaryRepo.attendanceRecords = []; // No attendance = present days 0 in this simplified repo test
    leaveRepo.policies = [
      LeavePolicyModel(
        leaveType: 'casual',
        displayName: 'Casual Leave',
        isLimited: true,
        academicYearLimit: 12,
        monthlyAccrualAmount: 1,
        accrualEligibilityMinDays: 0,
        maxCarryForward: 0,
        salaryDeductionRule: 'paid',
        documentationRequiredDays: 3,
        reversalBehavior: 'credit_back',
        minLeadHours: 0,
        maxHolidaysForAccrual: 4,
        isActive: true,
      ),
      LeavePolicyModel(
        leaveType: 'other',
        displayName: 'Other',
        isLimited: false,
        academicYearLimit: 0,
        monthlyAccrualAmount: 0,
        accrualEligibilityMinDays: 0,
        maxCarryForward: 0,
        salaryDeductionRule: 'unpaid',
        documentationRequiredDays: 0,
        reversalBehavior: 'no_reversion',
        minLeadHours: 0,
        maxHolidaysForAccrual: 0,
        isActive: true,
      ),
    ];

    // 2. Run Service
    final result = await service.generateMonthlySalary(
      'user-123',
      2024,
      3,
    );

    // 3. Verify
    expect(result.dataOrNull, isNotNull);
    final record = result.dataOrNull!;
    
    // Check calculations (31000 for full month, no deductions)
    expect(record.calculatedBase, 31000);
    expect(record.deductions, 0);
    expect(record.netSalary, 31000);

    // Verify Repository Calls
    expect(salaryRepo.lastSavedSalary, isNotNull);
    expect(salaryRepo.lastSavedSalary!.netSalary, 31000);

    // Verify Audit Logs
    expect(auditRepo.logs.any((l) => l['actionType'] == 'CALCULATE'), true);
  });

  test('Full Salary Generation - With Deductions (Absent)', () async {
    // 1. Setup Mock Data
    salaryRepo.profileData = {
      'id': 'user-123',
      'full_name': 'John Doe',
      'basic_salary': 31000.0,
      'salary_type': 'fixed',
      'late_penalty_amount': 100.0,
      'date_of_joining': '2023-01-01',
    };
    salaryRepo.activeYearData = {'id': 'year-2024'};
    salaryRepo.attendanceRecords = [
      {'status': 'absent', 'date': '2024-03-01', 'is_sandwich_applied': false},
    ];
    leaveRepo.policies = [
      LeavePolicyModel(
        leaveType: 'casual',
        displayName: 'Casual Leave',
        isLimited: true,
        academicYearLimit: 12,
        monthlyAccrualAmount: 1,
        accrualEligibilityMinDays: 0,
        maxCarryForward: 0,
        salaryDeductionRule: 'paid',
        documentationRequiredDays: 3,
        reversalBehavior: 'credit_back',
        minLeadHours: 0,
        maxHolidaysForAccrual: 4,
        isActive: true,
      ),
      LeavePolicyModel(
        leaveType: 'other',
        displayName: 'Other',
        isLimited: false,
        academicYearLimit: 0,
        monthlyAccrualAmount: 0,
        accrualEligibilityMinDays: 0,
        maxCarryForward: 0,
        salaryDeductionRule: 'unpaid',
        documentationRequiredDays: 0,
        reversalBehavior: 'no_reversion',
        minLeadHours: 0,
        maxHolidaysForAccrual: 0,
        isActive: true,
      ),
    ];

    // 2. Run
    final result = await service.generateMonthlySalary('user-123', 2024, 3);

    // 3. Verify
    expect(result.dataOrNull, isNotNull);
    final record = result.dataOrNull!;
    expect(record.deductions, 1000);
    expect(record.netSalary, 30000);
  });
}

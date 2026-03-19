import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../repositories/salary_repository.dart';
import '../../repositories/attendance_repository.dart';
import '../../repositories/leave_repository.dart';
import '../../repositories/audit_log_repository.dart';
import 'salary_service.dart';
import 'salary_calculator.dart';
import 'penalty_engine.dart';
import 'eligibility_engine.dart';

final salaryRepositoryProvider = Provider<SalaryRepository>((ref) {
  return SalaryRepository();
});

final salaryCalculatorProvider = Provider<SalaryCalculator>((ref) => SalaryCalculator());
final penaltyEngineProvider = Provider<PenaltyEngine>((ref) => PenaltyEngine());
final eligibilityEngineProvider = Provider<EligibilityEngine>((ref) => EligibilityEngine());

final salaryServiceProvider = Provider<SalaryService>((ref) {
  return SalaryService(
    salaryRepo: ref.watch(salaryRepositoryProvider),
    attendanceRepo: AttendanceRepository(), // Or use a provider if available
    leaveRepo: LeaveRepository(),           // Or use a provider if available
    auditRepo: AuditLogRepository(),       // Or use a provider if available
    calculator: ref.watch(salaryCalculatorProvider),
    penalty: ref.watch(penaltyEngineProvider),
    eligibility: ref.watch(eligibilityEngineProvider),
  );
});

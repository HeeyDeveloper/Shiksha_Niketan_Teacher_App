import 'package:shiksha_niketan/data/repositories/salary_repository.dart';
import 'package:shiksha_niketan/data/repositories/attendance_repository.dart';
import 'package:shiksha_niketan/data/repositories/leave_repository.dart';
import 'package:shiksha_niketan/data/repositories/audit_log_repository.dart';
import 'package:shiksha_niketan/data/models/dto/salary_dto.dart';
import 'package:shiksha_niketan/data/models/leave_policy_model.dart';
import 'package:shiksha_niketan/data/models/leave_balance_model.dart';

class FakeSalaryRepository implements SalaryRepository {
  Map<String, dynamic>? profileData;
  Map<String, dynamic>? resignationData;
  Map<String, dynamic>? activeYearData;
  List<String> holidays = [];
  List<Map<String, dynamic>> attendanceRecords = [];
  SalaryDto? lastSavedSalary;

  @override
  Future<Map<String, dynamic>> fetchRawProfile(String userId) async {
    if (profileData == null) throw Exception('Profile not found');
    return profileData!;
  }

  @override
  Future<Map<String, dynamic>?> fetchRawResignation(String userId) async => resignationData;

  @override
  Future<Map<String, dynamic>?> fetchActiveAcademicYear() async => activeYearData;

  @override
  Future<List<String>> fetchHolidaysInRange({required String start, required String end}) async => holidays;

  @override
  Future<List<Map<String, dynamic>>> fetchAttendanceRecords({
    required String userId,
    required String start,
    required String end,
  }) async => attendanceRecords;

  @override
  Future<SalaryDto?> fetchSalaryRecord(String userId, String monthYear) async => lastSavedSalary;

  @override
  Future<void> saveSalaryRecord(SalaryDto dto) async => lastSavedSalary = dto;

  @override
  Future<void> markAttendanceAsPaid(String attendanceId, String leaveType) async {}
  
  // Ignore legacy methods
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeAttendanceRepository implements AttendanceRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeLeaveRepository implements LeaveRepository {
  List<LeavePolicyModel> policies = [];
  LeaveBalanceModel? balance;

  @override
  Future<List<LeavePolicyModel>> getLeavePolicies() async => policies;

  @override
  Future<LeaveBalanceModel?> getLeaveBalance(String userId, String academicYearId, String leaveType) async => balance;

  @override
  Future<void> updateBalance({
    required String userId,
    required String academicYearId,
    required String leaveType,
    required double amount,
    required String reason,
    String? adminId,
    bool isAccumulation = false,
  }) async {
    if (balance != null) {
      balance = LeaveBalanceModel(
        id: balance!.id,
        userId: balance!.userId,
        academicYearId: balance!.academicYearId,
        leaveType: balance!.leaveType,
        currentBalance: balance!.currentBalance + amount,
        accumulatedBalance: balance!.accumulatedBalance,
        monthlyAccruals: balance!.monthlyAccruals,
        updatedAt: balance!.updatedAt,
      );
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeAuditLogRepository implements AuditLogRepository {
  List<Map<String, dynamic>> logs = [];

  @override
  Future<void> logAction({
    required String actionType,
    required String moduleName,
    String? recordId,
    dynamic oldValue,
    dynamic newValue,
    String? reason,
  }) async {
    logs.add({
      'actionType': actionType,
      'moduleName': moduleName,
      'recordId': recordId,
      'oldValue': oldValue,
      'newValue': newValue,
      'reason': reason,
    });
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ignore_for_file: constant_identifier_names


enum LeaveStatus { pending, approved, rejected, cancelled }

enum LeaveType { sick, casual, emergency, maternity, paternity, unpaid_emergency, other }

class LeaveRequestModel {
  final String? id;
  final String userId;
  final LeaveType leaveType;
  final DateTime startDate;
  final DateTime endDate;
  final String reason;
  final LeaveStatus status;
  final String? adminRemarks;
  final DateTime? appliedAt;
  final DateTime? reviewedAt;
  final String? reviewedBy;
  final String? appliedByAdmin;
  final String? leaveSource;
  final bool isAdminApplied;
  final String? previousStatus;
  final String? documentUrl;
  final bool isHalfDay;
  final String? halfDayPeriod;

  LeaveRequestModel({
    this.id,
    required this.userId,
    required this.leaveType,
    required this.startDate,
    required this.endDate,
    required this.reason,
    this.status = LeaveStatus.pending,
    this.adminRemarks,
    this.appliedAt,
    this.reviewedAt,
    this.reviewedBy,
    this.appliedByAdmin,
    this.leaveSource,
    this.isAdminApplied = false,
    this.previousStatus,
    this.documentUrl,
    this.isHalfDay = false,
    this.halfDayPeriod,
  });

  factory LeaveRequestModel.fromJson(Map<String, dynamic> json) {
    return LeaveRequestModel(
      id: json['id'],
      userId: json['user_id'],
      leaveType: LeaveType.values.firstWhere(
        (e) => e.toString().split('.').last == json['leave_type'],
        orElse: () => LeaveType.other,
      ),
      startDate: DateTime.parse(json['start_date']),
      endDate: DateTime.parse(json['end_date']),
      reason: json['reason'],
      status: LeaveStatus.values.firstWhere(
        (e) => e.toString().split('.').last == json['status'],
        orElse: () => LeaveStatus.pending,
      ),
      adminRemarks: json['admin_remarks'],
      appliedAt: json['applied_at'] != null ? DateTime.parse(json['applied_at']) : null,
      reviewedAt: json['reviewed_at'] != null ? DateTime.parse(json['reviewed_at']) : null,
      reviewedBy: json['reviewed_by'],
      appliedByAdmin: json['applied_by_admin'],
      leaveSource: json['leave_source'],
      isAdminApplied: json['is_admin_applied'] ?? false,
      previousStatus: json['previous_status'],
      documentUrl: json['document_url'],
      isHalfDay: json['is_half_day'] ?? false,
      halfDayPeriod: json['half_day_period'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      'user_id': userId,
      'leave_type': leaveType.toString().split('.').last,
      'start_date': startDate.toIso8601String().split('T')[0],
      'end_date': endDate.toIso8601String().split('T')[0],
      'reason': reason,
      'status': status.toString().split('.').last,
      'admin_remarks': adminRemarks,
      'reviewed_by': reviewedBy,
      'applied_by_admin': appliedByAdmin,
      'leave_source': leaveSource,
      'is_admin_applied': isAdminApplied,
      'previous_status': previousStatus,
      'document_url': documentUrl,
      'is_half_day': isHalfDay,
      'half_day_period': halfDayPeriod,
    };
  }
}

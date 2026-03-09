class AttendanceModel {
  final String id;
  final String userId;
  final DateTime date;
  final DateTime? checkIn;
  final DateTime? checkOut;
  final String status;
  final bool isAdminOverride;
  final String? adminId;
  final DateTime? overrideTimestamp;
  final String? previousStatus;
  final String? overrideReason;
  final DateTime? originalCheckIn;
  final DateTime? originalCheckOut;
  final double workedHours;

  AttendanceModel({
    required this.id,
    required this.userId,
    required this.date,
    this.checkIn,
    this.checkOut,
    required this.status,
    required this.workedHours,
    this.isAdminOverride = false,
    this.adminId,
    this.overrideTimestamp,
    this.previousStatus,
    this.overrideReason,
    this.originalCheckIn,
    this.originalCheckOut,
  });

  factory AttendanceModel.fromJson(Map<String, dynamic> json) {
    return AttendanceModel(
      id: json['id'],
      userId: json['user_id'],
      date: DateTime.parse(json['date']),
      checkIn: json['check_in'] != null ? DateTime.parse(json['check_in']) : null,
      checkOut: json['check_out'] != null ? DateTime.parse(json['check_out']) : null,
      status: json['status'],
      workedHours: (json['worked_hours'] as num).toDouble(),
      isAdminOverride: json['is_admin_override'] ?? false,
      adminId: json['admin_id'],
      overrideTimestamp: json['override_timestamp'] != null ? DateTime.parse(json['override_timestamp']) : null,
      previousStatus: json['previous_status'],
      overrideReason: json['override_reason'],
      originalCheckIn: json['original_check_in'] != null ? DateTime.parse(json['original_check_in']) : null,
      originalCheckOut: json['original_check_out'] != null ? DateTime.parse(json['original_check_out']) : null,
    );
  }
}

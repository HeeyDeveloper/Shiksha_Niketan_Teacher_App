import 'package:supabase_flutter/supabase_flutter.dart';

enum ResignationStatus { pending, approved, rejected }

class ResignationModel {
  final String id;
  final String userId;
  final DateTime resignationDate;
  final DateTime lastWorkingDay;
  final String reason;
  final ResignationStatus status;
  final DateTime createdAt;
  final String? reviewedBy;
  final String? reviewNotes;
  final DateTime? reviewedAt;
  
  // Join fields
  final String? staffName;

  ResignationModel({
    required this.id,
    required this.userId,
    required this.resignationDate,
    required this.lastWorkingDay,
    required this.reason,
    required this.status,
    required this.createdAt,
    this.reviewedBy,
    this.reviewNotes,
    this.reviewedAt,
    this.staffName,
  });

  factory ResignationModel.fromJson(Map<String, dynamic> json) {
    return ResignationModel(
      id: json['id'],
      userId: json['user_id'],
      resignationDate: DateTime.parse(json['resignation_date']),
      lastWorkingDay: DateTime.parse(json['last_working_day']),
      reason: json['reason'],
      status: ResignationStatus.values.firstWhere((e) => e.name == json['status']),
      createdAt: DateTime.parse(json['created_at']),
      reviewedBy: json['reviewed_by'],
      reviewNotes: json['review_notes'],
      reviewedAt: json['reviewed_at'] != null ? DateTime.parse(json['reviewed_at']) : null,
      staffName: json['profiles!resignations_user_id_fkey']?['full_name'],
    );
  }

  Map<String, dynamic> toJson() => {
    'user_id': userId,
    'resignation_date': resignationDate.toIso8601String().split('T')[0],
    'last_working_day': lastWorkingDay.toIso8601String().split('T')[0],
    'reason': reason,
    'status': status.name,
    if (reviewedBy != null) 'reviewed_by': reviewedBy,
    if (reviewNotes != null) 'review_notes': reviewNotes,
    if (reviewedAt != null) 'reviewed_at': reviewedAt?.toIso8601String(),
  };
}

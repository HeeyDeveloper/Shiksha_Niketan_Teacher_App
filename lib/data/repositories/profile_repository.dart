import 'package:supabase_flutter/supabase_flutter.dart';

class ProfileModel {
  final String id;
  final String email;
  final String fullName;
  final String role;
  final String salaryType;
  final String? employeeId;
  final String? assignedShiftId;
  final String? phone;
  final String? avatarUrl;

  ProfileModel({
    required this.id,
    required this.email,
    required this.fullName,
    required this.role,
    required this.salaryType,
    this.employeeId,
    this.assignedShiftId,
    this.phone,
    this.avatarUrl,
  });

  factory ProfileModel.fromJson(Map<String, dynamic> json) {
    return ProfileModel(
      id: json['id'],
      email: json['email'] ?? '',
      fullName: json['full_name'] ?? '',
      role: json['role'] ?? 'teacher',
      salaryType: json['salary_type'] ?? 'fixed',
      employeeId: json['employee_id'],
      assignedShiftId: json['assigned_shift_id'],
      phone: json['phone'],
      avatarUrl: json['avatar_url'],
    );
  }
}

class ProfileRepository {
  final _supabase = Supabase.instance.client;

  Future<ProfileModel> getProfile(String userId) async {
    final response = await _supabase.from('profiles').select().eq('id', userId).single();
    return ProfileModel.fromJson(response);
  }

  Future<void> updateProfile(ProfileModel profile) async {
    await _supabase.from('profiles').update({
      'full_name': profile.fullName,
      'salary_type': profile.salaryType,
      'phone': profile.phone,
      'avatar_url': profile.avatarUrl,
    }).eq('id', profile.id);
  }
}

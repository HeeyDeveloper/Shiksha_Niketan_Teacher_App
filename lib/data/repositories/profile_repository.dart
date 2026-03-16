import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shiksha_niketan/core/utils/stream_resilience.dart';

class ProfileModel {
  final String id;
  final String email;
  final String fullName;
  final String role;
  final String salaryType;
  final String? employeeId;
  final String? weekdayShiftId;
  final String? saturdayShiftId;
  final String? holidayWorkingShiftId;
  final String? shiftEffectiveFrom;
  final String? shiftEffectiveTo;
  final String? phone;
  final String? avatarUrl;
  final DateTime? dateOfJoining;
  final String gender;
  final double basicSalary;
  final String? department;

  ProfileModel({
    required this.id,
    required this.email,
    required this.fullName,
    required this.role,
    required this.salaryType,
    this.employeeId,
    this.weekdayShiftId,
    this.saturdayShiftId,
    this.holidayWorkingShiftId,
    this.shiftEffectiveFrom,
    this.shiftEffectiveTo,
    this.phone,
    this.avatarUrl,
    this.dateOfJoining,
    this.gender = 'not_set',
    this.basicSalary = 0,
    this.department,
  });

  factory ProfileModel.fromJson(Map<String, dynamic> json) {
    return ProfileModel(
      id: json['id'],
      email: json['email'] ?? '',
      fullName: json['full_name'] ?? '',
      role: json['role'] ?? 'teacher',
      salaryType: json['salary_type'] ?? 'fixed',
      employeeId: json['employee_id'],
      weekdayShiftId: json['weekday_shift_id'] ?? json['assigned_shift_id'],
      saturdayShiftId: json['saturday_shift_id'],
      holidayWorkingShiftId: json['holiday_working_shift_id'],
      shiftEffectiveFrom: json['shift_effective_from'],
      shiftEffectiveTo: json['shift_effective_to'],
      phone: json['phone'],
      avatarUrl: json['avatar_url'],
      dateOfJoining: json['date_of_joining'] != null ? DateTime.parse(json['date_of_joining']) : null,
      gender: json['gender'] ?? 'not_set',
      basicSalary: (json['basic_salary'] as num?)?.toDouble() ?? 0,
      department: json['department'],
    );
  }
}

class ProfileRepository {
  final _supabase = Supabase.instance.client;

  Future<ProfileModel> getProfile(String userId) async {
    final response = await StreamResilience.resilientAsync(
      () => _supabase.from('profiles').select().eq('id', userId).single(),
      debugLabel: 'GetProfile',
    );
    return ProfileModel.fromJson(response);
  }

  Future<void> updateProfile(ProfileModel profile) async {
    await _supabase.from('profiles').update({
      'full_name': profile.fullName,
      'salary_type': profile.salaryType,
      'phone': profile.phone,
      'avatar_url': profile.avatarUrl,
      'date_of_joining': profile.dateOfJoining?.toIso8601String().split('T')[0],
      'gender': profile.gender,
      'basic_salary': profile.basicSalary,
      'weekday_shift_id': profile.weekdayShiftId,
      'saturday_shift_id': profile.saturdayShiftId,
      'holiday_working_shift_id': profile.holidayWorkingShiftId,
      'shift_effective_from': profile.shiftEffectiveFrom,
      'shift_effective_to': profile.shiftEffectiveTo,
      'department': profile.department,
    }).eq('id', profile.id);
  }
}

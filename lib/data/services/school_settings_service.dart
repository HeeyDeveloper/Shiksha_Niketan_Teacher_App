import 'package:supabase_flutter/supabase_flutter.dart';

class SchoolSettingsModel {
  final String id;
  final String schoolName;
  final String? address;
  final String? email;
  final String? phone;
  final String? website;
  final String? logoUrl;
  final int academicStartMonth; // 1-12

  SchoolSettingsModel({
    required this.id,
    required this.schoolName,
    this.address,
    this.email,
    this.phone,
    this.website,
    this.logoUrl,
    this.academicStartMonth = 4,
  });

  factory SchoolSettingsModel.fromJson(Map<String, dynamic> json) {
    return SchoolSettingsModel(
      id: json['id'],
      schoolName: json['school_name'] ?? 'Shiksha Niketan',
      address: json['address'],
      email: json['email'],
      phone: json['phone'],
      website: json['website'],
      logoUrl: json['logo_url'],
      academicStartMonth: json['academic_start_month'] ?? 4,
    );
  }
}

class SchoolSettingsService {
  final _supabase = Supabase.instance.client;

  Future<SchoolSettingsModel> fetchSettings() async {
    final data = await _supabase.from('school_settings').select().single();
    return SchoolSettingsModel.fromJson(data);
  }

  Future<void> updateSettings(SchoolSettingsModel settings) async {
    await _supabase.from('school_settings').upsert({
      'id': settings.id,
      'school_name': settings.schoolName,
      'address': settings.address,
      'email': settings.email,
      'phone': settings.phone,
      'website': settings.website,
      'logo_url': settings.logoUrl,
      'academic_start_month': settings.academicStartMonth,
      'updated_at': DateTime.now().toIso8601String(),
    });
  }
}

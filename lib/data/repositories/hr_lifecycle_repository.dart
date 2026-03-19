import 'dart:io';

import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/foundation.dart';

import '../services/notification_service.dart';
import '../services/pdf_service.dart';
import '../services/school_settings_service.dart';
import '../services/whatsapp_service.dart';
import './audit_log_repository.dart';

class HrLifecycleRepository {
  HrLifecycleRepository({
    SupabaseClient? supabase,
    PdfService? pdfService,
    SchoolSettingsService? schoolSettingsService,
    WhatsAppService? whatsappService,
  })  : _supabase = supabase ?? Supabase.instance.client,
        _pdfService = pdfService ?? PdfService(),
        _schoolSettingsService = schoolSettingsService ?? SchoolSettingsService(),
        _whatsAppService = whatsappService ?? WhatsAppService();

  final SupabaseClient _supabase;
  final PdfService _pdfService;
  final SchoolSettingsService _schoolSettingsService;
  final WhatsAppService _whatsAppService;
  final _audit = AuditLogRepository();
  final _notifications = NotificationService();

  static const String modulesSettingId = 'hr_management_modules';
  static const String resignationPolicySettingId = 'hr_resignation_policy';
  static const String statusCatalogsSettingId = 'hr_status_catalogs';
  static const String appraisalConfigSettingId = 'hr_appraisal_config';
  static const String incrementConfigSettingId = 'hr_increment_config';
  static const String whatsappSettingsSettingId = 'hr_whatsapp_settings';

  static const Map<String, dynamic> defaultModuleConfig = {
    'resignation_management': true,
    'appointment_letter_automation': true,
    'appraisal_management': true,
    'increment_engine': true,
    'whatsapp_onboarding': true,
    'custom_profile_fields': <Map<String, dynamic>>[],
  };

  static const Map<String, dynamic> defaultResignationPolicy = {
    'default_notice_period': 30,
    'role_based_notice_periods': {
      'admin': 60,
      'teacher': 30,
      'accountant': 30,
    },
    'buyout_enabled': false,
    'buyout_formula': 'per_day_salary * remaining_notice_days',
  };

  static const Map<String, dynamic> defaultStatusCatalogs = {
    'resignation_statuses': [
      'submitted',
      'under_review',
      'approved',
      'rejected',
      'withdrawn',
      'exited',
    ],
    'approval_statuses': ['pending', 'approved', 'rejected'],
    'employment_statuses': [
      'active',
      'probation',
      'notice_period',
      'resigned',
      'terminated',
    ],
  };

  static const Map<String, dynamic> defaultAppraisalConfig = {
    'criteria': [
      {'key': 'attendance', 'label': 'Attendance', 'max_score': 10},
      {'key': 'discipline', 'label': 'Discipline', 'max_score': 10},
      {'key': 'performance', 'label': 'Performance', 'max_score': 10},
    ],
    'score_bands': [
      {'min_score': 26, 'increment_pct': 12},
      {'min_score': 20, 'increment_pct': 8},
      {'min_score': 15, 'increment_pct': 5},
    ],
  };

  static const Map<String, dynamic> defaultIncrementConfig = {
    'auto_apply_on_approval': true,
    'rounding_mode': 'nearest_rupee',
    'default_effective_day': 1,
  };

  static const Map<String, dynamic> defaultWhatsAppConfig = {
    'is_enabled': false,
    'provider': '',
    'business_number': '',
    'template_name': 'staff_onboarding_appointment',
    'template_id': '',
    'retry_count': 2,
    'auto_send_onboarding': true,
  };

  Future<Map<String, dynamic>> getModuleConfig() async {
    return _getSystemSetting(modulesSettingId, defaultModuleConfig);
  }

  Future<Map<String, dynamic>> getResignationPolicy() async {
    return _getSystemSetting(
      resignationPolicySettingId,
      defaultResignationPolicy,
    );
  }

  Future<Map<String, dynamic>> getStatusCatalogs() async {
    return _getSystemSetting(statusCatalogsSettingId, defaultStatusCatalogs);
  }

  Future<Map<String, dynamic>> getAppraisalConfig() async {
    return _getSystemSetting(appraisalConfigSettingId, defaultAppraisalConfig);
  }

  Future<Map<String, dynamic>> getIncrementConfig() async {
    return _getSystemSetting(incrementConfigSettingId, defaultIncrementConfig);
  }

  Future<Map<String, dynamic>> getWhatsAppConfig() async {
    return _getSystemSetting(whatsappSettingsSettingId, defaultWhatsAppConfig);
  }

  Future<void> saveSystemSetting({
    required String id,
    required Map<String, dynamic> value,
  }) async {
    await _supabase.from('system_settings').upsert({
      'id': id,
      'value': value,
      'updated_at': DateTime.now().toIso8601String(),
    });
  }

  Future<List<Map<String, dynamic>>> fetchStaffDirectory() async {
    final response = await _supabase
        .from('profiles')
        .select(
          'id, full_name, email, phone, role, employee_id, department, position, basic_salary, date_of_joining',
        )
        .order('full_name');
    return List<Map<String, dynamic>>.from(response);
  }

  Future<Map<String, dynamic>> fetchStaffProfileBundle(String staffId) async {
    final profile = await _supabase
        .from('profiles')
        .select(
          'id, full_name, email, phone, role, employee_id, department, position, basic_salary, date_of_joining',
        )
        .eq('id', staffId)
        .single();

    final hrProfile = await ensureStaffHrProfile(
      staffId,
      profile: Map<String, dynamic>.from(profile),
    );

    return {
      ...Map<String, dynamic>.from(profile),
      'hr_profile': hrProfile,
    };
  }

  Future<Map<String, dynamic>> ensureStaffHrProfile(
    String staffId, {
    Map<String, dynamic>? profile,
  }) async {
    final baseProfile = profile ??
        await _supabase
            .from('profiles')
            .select('id, role, position')
            .eq('id', staffId)
            .single();

    final existing = await _supabase
        .from('staff_hr_profiles')
        .select()
        .eq('staff_id', staffId)
        .maybeSingle();

    if (existing != null) {
      return Map<String, dynamic>.from(existing);
    }

    final resignationPolicy = await getResignationPolicy();
    final role = (baseProfile['role'] ?? '').toString().toLowerCase();
    final roleNoticePeriods = Map<String, dynamic>.from(
      resignationPolicy['role_based_notice_periods'] ?? const {},
    );

    final created = {
      'staff_id': staffId,
      'official_designation':
          (baseProfile['position'] ?? '').toString().trim().isNotEmpty
              ? baseProfile['position']
              : _humanizeRole(role),
      'probation_period_months': 6,
      'notice_period_days':
          (roleNoticePeriods[role] as num?)?.toInt() ??
              (resignationPolicy['default_notice_period'] as num?)?.toInt() ??
              30,
      'employment_status': 'active',
      'onboarding_status': 'draft',
      'custom_fields': <String, dynamic>{},
      'metadata': <String, dynamic>{},
      'updated_at': DateTime.now().toIso8601String(),
    };

    final upserted = await _supabase
        .from('staff_hr_profiles')
        .upsert(created)
        .select()
        .single();

    return Map<String, dynamic>.from(upserted);
  }

  Future<void> saveStaffHrProfile({
    required String staffId,
    required String designation,
    required int probationMonths,
    required int noticePeriodDays,
    required String employmentStatus,
    String? reportingManager,
    Map<String, dynamic>? customFields,
    Map<String, dynamic>? metadata,
  }) async {
    await _supabase.from('staff_hr_profiles').upsert({
      'staff_id': staffId,
      'official_designation': designation,
      'probation_period_months': probationMonths,
      'notice_period_days': noticePeriodDays,
      'employment_status': employmentStatus,
      'reporting_manager': reportingManager,
      'custom_fields': customFields ?? <String, dynamic>{},
      'metadata': metadata ?? <String, dynamic>{},
      'updated_at': DateTime.now().toIso8601String(),
    });

    await _audit.logAction(
      actionType: 'UPSERT',
      moduleName: 'HR_PROFILE',
      recordId: staffId,
      newValue: {
        'official_designation': designation,
        'probation_period_months': probationMonths,
        'notice_period_days': noticePeriodDays,
        'employment_status': employmentStatus,
      },
      reason: 'Updated HR profile settings',
    );
  }

  Future<List<Map<String, dynamic>>> fetchTemplates({String? moduleKey}) async {
    var query = _supabase.from('hr_document_templates').select();
    if (moduleKey != null && moduleKey.trim().isNotEmpty) {
      query = query.eq('module_key', moduleKey);
    }
    final response = await query.order('is_default', ascending: false).order(
          'template_name',
        );
    return List<Map<String, dynamic>>.from(response);
  }

  Future<Map<String, dynamic>?> fetchDefaultTemplate(String moduleKey) async {
    final response = await _supabase
        .from('hr_document_templates')
        .select()
        .eq('module_key', moduleKey)
        .eq('is_enabled', true)
        .order('is_default', ascending: false)
        .order('updated_at', ascending: false)
        .limit(1)
        .maybeSingle();
    if (response == null) return null;
    return Map<String, dynamic>.from(response);
  }

  Future<Map<String, dynamic>> saveTemplate({
    String? templateId,
    required String moduleKey,
    required String templateName,
    required String subject,
    required String body,
    required String headerText,
    required String footerText,
    required List<String> supportedVariables,
    required bool isEnabled,
    required bool isDefault,
  }) async {
    if (isDefault) {
      await _supabase
          .from('hr_document_templates')
          .update({'is_default': false}).eq('module_key', moduleKey);
    }

    final userId = _supabase.auth.currentUser?.id;
    final payload = {
      'module_key': moduleKey,
      'template_name': templateName,
      'template_subject': subject,
      'template_body': body,
      'header_text': headerText,
      'footer_text': footerText,
      'supported_variables': supportedVariables,
      'is_enabled': isEnabled,
      'is_default': isDefault,
      'updated_by': userId,
      'updated_at': DateTime.now().toIso8601String(),
    };

    late final Map<String, dynamic> saved;
    if (templateId == null) {
      saved = Map<String, dynamic>.from(
        await _supabase
            .from('hr_document_templates')
            .insert({
              ...payload,
              'created_by': userId,
            })
            .select()
            .single(),
      );
    } else {
      saved = Map<String, dynamic>.from(
        await _supabase
            .from('hr_document_templates')
            .update(payload)
            .eq('id', templateId)
            .select()
            .single(),
      );
    }

    await _audit.logAction(
      actionType: templateId == null ? 'INSERT' : 'UPDATE',
      moduleName: 'HR_TEMPLATE',
      recordId: saved['id']?.toString(),
      newValue: saved,
      reason: 'Saved $moduleKey template',
    );

    return saved;
  }

  Future<List<Map<String, dynamic>>> fetchStaffDocuments(String staffId) async {
    final response = await _supabase
        .from('staff_documents')
        .select()
        .eq('staff_id', staffId)
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(response);
  }

  Future<String> getSignedUrl(String storagePath) async {
    try {
      if (storagePath.isEmpty || storagePath.startsWith('http')) return storagePath;
      return await _supabase.storage
          .from('staff-documents')
          .createSignedUrl(storagePath, 86400); // 24 hours expiry
    } catch (e) {
      debugPrint('Error generating signed URL: $e');
      return '';
    }
  }

  Future<void> deleteStaffDocument({
    required String documentId,
    required String storagePath,
  }) async {
    // 1. Delete from database
    await _supabase.from('staff_documents').delete().eq('id', documentId);

    // 2. Delete from storage if storagePath is provided
    if (storagePath.trim().isNotEmpty) {
      try {
        await _supabase.storage.from('staff-documents').remove([storagePath]);
      } catch (e) {
        // Log storage deletion failure but don't block the UI
        debugPrint('Storage deletion failed for $storagePath: $e');
      }
    }

    // 3. Log the action
    await _audit.logAction(
      actionType: 'DELETE',
      moduleName: 'STAFF_DOCUMENT',
      recordId: documentId,
      reason: 'Permanently deleted staff document and associated file',
    );
  }

  Future<List<Map<String, dynamic>>> fetchCommunicationLogs({
    String? staffId,
  }) async {
    var query = _supabase.from('whatsapp_message_logs').select();
    if (staffId != null && staffId.trim().isNotEmpty) {
      query = query.eq('staff_id', staffId);
    }
    final response = await query.order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(response);
  }

  Future<Map<String, dynamic>> generateAppointmentLetter({
    required String staffId,
    String? templateId,
    bool sendWhatsApp = false,
  }) async {
    final bundle = await fetchStaffProfileBundle(staffId);
    final hrProfile = Map<String, dynamic>.from(bundle['hr_profile'] ?? const {});
    final template = templateId == null
        ? await fetchDefaultTemplate('appointment_letter')
        : await _supabase
            .from('hr_document_templates')
            .select()
            .eq('id', templateId)
            .single();

    if (template == null) {
      throw Exception('No enabled appointment letter template found.');
    }

    final school = await _schoolSettingsService.fetchSettings();
    final variables = _buildTemplateVariables(
      bundle: bundle,
      hrProfile: hrProfile,
      schoolName: school.schoolName,
      effectiveDate: _safeDateString(bundle['date_of_joining']),
      salaryText: _currency((bundle['basic_salary'] as num?)?.toDouble() ?? 0),
    );
    final body = _renderTemplate(
      (template['template_body'] ?? '').toString(),
      variables,
    );

    final file = await _pdfService.generateOfficialLetter(
      school: school,
      title: (template['template_subject'] ?? 'Appointment Letter').toString(),
      recipientName: (bundle['full_name'] ?? 'Staff').toString(),
      subject: (template['header_text'] ?? 'Appointment Letter').toString(),
      body: body,
      detailRows: {
        'Employee ID': (bundle['employee_id'] ?? 'N/A').toString(),
        'Designation': variables['{{designation}}'] ?? 'Staff',
        'Joining Date': variables['{{joining_date}}'] ?? 'N/A',
        'Salary': variables['{{salary}}'] ?? 'N/A',
        'Probation': variables['{{probation_period}}'] ?? 'N/A',
        'Notice Period': variables['{{notice_period}}'] ?? 'N/A',
      },
      footerNote: (template['footer_text'] ?? school.schoolName).toString(),
      filePrefix: 'appointment_letter',
    );

    final upload = await _uploadManagedFile(
      staffId: staffId,
      file: file,
      folder: 'official',
      fileName:
          'appointment_letter_${DateTime.now().millisecondsSinceEpoch}.pdf',
    );

    final savedDocument = Map<String, dynamic>.from(
      await _supabase
          .from('staff_documents')
          .insert({
            'staff_id': staffId,
            'document_type': 'appointment_letter',
            'title':
                'Appointment Letter - ${(bundle['full_name'] ?? 'Staff').toString()}',
            'storage_path': upload['storage_path'],
            'public_url': upload['public_url'],
            'template_id': template['id'],
            'generated_by': _supabase.auth.currentUser?.id,
            'metadata': {
              'template_name': template['template_name'],
              'variables': variables,
            },
          })
          .select()
          .single(),
    );

    await _supabase.from('staff_hr_profiles').upsert({
      'staff_id': staffId,
      'onboarding_status': 'approved',
      'appointment_template_id': template['id'],
      'onboarding_approved_at': DateTime.now().toIso8601String(),
      'updated_at': DateTime.now().toIso8601String(),
    });

    var whatsappSent = false;
    if (sendWhatsApp) {
      whatsappSent = await sendAppointmentLetterOnWhatsApp(
        staffId: staffId,
        documentUrl: upload['public_url'] as String,
      );
    }

    await _audit.logAction(
      actionType: 'GENERATE',
      moduleName: 'APPOINTMENT_LETTER',
      recordId: savedDocument['id']?.toString(),
      newValue: {
        'staff_id': staffId,
        'template_id': template['id'],
        'document_url': upload['public_url'],
        'whatsapp_sent': whatsappSent,
      },
      reason: 'Generated appointment letter',
    );

    return {
      'document': savedDocument,
      'template': Map<String, dynamic>.from(template),
      'whatsapp_sent': whatsappSent,
    };
  }

  Future<bool> sendAppointmentLetterOnWhatsApp({
    required String staffId,
    String? documentUrl,
  }) async {
    final bundle = await fetchStaffProfileBundle(staffId);
    final hrProfile = Map<String, dynamic>.from(bundle['hr_profile'] ?? const {});
    final config = await getWhatsAppConfig();
    final isEnabled = config['is_enabled'] == true;
    final templateName = (config['template_name'] ?? '').toString();
    final templateId = (config['template_id'] ?? '').toString();
    final provider = (config['provider'] ?? '').toString();

    if (!isEnabled || templateName.trim().isEmpty || provider.trim().isEmpty) {
      throw Exception(
        'WhatsApp onboarding is not configured. Update Admin Settings > HR Management.',
      );
    }

    var resolvedDocumentUrl = documentUrl ?? '';
    if (resolvedDocumentUrl.isEmpty) {
      final existingDocs = await fetchStaffDocuments(staffId);
      final appointmentDoc = existingDocs.firstWhere(
        (doc) => doc['document_type'] == 'appointment_letter',
        orElse: () => <String, dynamic>{},
      );
      resolvedDocumentUrl = (appointmentDoc['public_url'] ?? '').toString();
    }

    if (resolvedDocumentUrl.isEmpty) {
      final generated = await generateAppointmentLetter(
        staffId: staffId,
        sendWhatsApp: false,
      );
      final generatedDocument =
          Map<String, dynamic>.from(generated['document'] as Map);
      resolvedDocumentUrl = (generatedDocument['public_url'] ?? '').toString();
    }

    final school = await _schoolSettingsService.fetchSettings();
    final success = await _whatsAppService.sendStaffOnboarding(
      staffId: staffId,
      staffName: (bundle['full_name'] ?? 'Staff').toString(),
      schoolName: school.schoolName,
      designation: (hrProfile['official_designation'] ??
              bundle['position'] ??
              _humanizeRole((bundle['role'] ?? '').toString()))
          .toString(),
      joiningDate:
          _safeDateString(bundle['date_of_joining'], fallback: 'Not Provided'),
      pdfUrl: await getSignedUrl(resolvedDocumentUrl),
      templateName: templateName,
      templateId: templateId,
      provider: provider,
      retryCount: (config['retry_count'] as num?)?.toInt() ?? 0,
    );

    if (success) {
      await _supabase.from('staff_hr_profiles').upsert({
        'staff_id': staffId,
        'last_onboarding_sent_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      });
    } else {
      await _notifications.notifyAdmins(
        title: 'WhatsApp Onboarding Failed',
        message:
            'Appointment letter delivery failed for ${(bundle['full_name'] ?? 'Staff').toString()}.',
        type: 'hr_whatsapp_failure',
      );
    }

    return success;
  }

  Future<Map<String, dynamic>> processNewStaffOnboarding(String staffId) async {
    final moduleConfig = await getModuleConfig();
    final waConfig = await getWhatsAppConfig();
    final autoGenerate =
        moduleConfig['appointment_letter_automation'] == true;
    final autoSend = moduleConfig['whatsapp_onboarding'] == true &&
        waConfig['auto_send_onboarding'] == true;

    await ensureStaffHrProfile(staffId);

    if (!autoGenerate) {
      return {
        'generated': false,
        'whatsapp_sent': false,
      };
    }

    final result = await generateAppointmentLetter(
      staffId: staffId,
      sendWhatsApp: autoSend,
    );

    return {
      'generated': true,
      'whatsapp_sent': result['whatsapp_sent'] == true,
      'document': result['document'],
    };
  }

  Future<List<Map<String, dynamic>>> fetchResignations({
    String? staffId,
  }) async {
    var query = _supabase.from('staff_resignations').select();
    if (staffId != null && staffId.trim().isNotEmpty) {
      query = query.eq('staff_id', staffId);
    }
    final response = await query.order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(response);
  }

  Future<List<Map<String, dynamic>>> fetchExitClearanceItems(
    String resignationId,
  ) async {
    final response = await _supabase
        .from('staff_exit_clearance_items')
        .select()
        .eq('resignation_id', resignationId)
        .order('sort_order');
    return List<Map<String, dynamic>>.from(response);
  }

  Future<Map<String, dynamic>> fetchActiveExitClearanceTemplate() async {
    final template = await _supabase
        .from('staff_exit_clearance_templates')
        .select()
        .eq('is_active', true)
        .order('updated_at', ascending: false)
        .limit(1)
        .maybeSingle();

    if (template != null) {
      return Map<String, dynamic>.from(template);
    }

    return {
      'template_name': 'Default Exit Checklist',
      'items': [
        {'item_name': 'Identity Card Return'},
        {'item_name': 'Department Handover'},
        {'item_name': 'Finance Clearance'},
      ],
    };
  }

  Future<void> saveExitClearanceTemplate({
    required String templateName,
    required List<String> items,
  }) async {
    await _supabase
        .from('staff_exit_clearance_templates')
        .update({'is_active': false}).neq('template_name', '');

    await _supabase.from('staff_exit_clearance_templates').upsert({
      'template_name': templateName,
      'items': items
          .asMap()
          .entries
          .map(
            (entry) => {
              'item_name': entry.value,
              'sort_order': entry.key,
            },
          )
          .toList(),
      'is_active': true,
      'updated_at': DateTime.now().toIso8601String(),
    }, onConflict: 'template_name');

    await _audit.logAction(
      actionType: 'UPSERT',
      moduleName: 'EXIT_CLEARANCE_TEMPLATE',
      recordId: templateName,
      newValue: {'items': items},
      reason: 'Updated exit clearance checklist',
    );
  }

  Future<Map<String, dynamic>> submitResignation({
    required String staffId,
    required String reason,
    required DateTime preferredLastWorkingDate,
    String? comments,
    File? supportingFile,
    Uint8List? supportingBytes,
    String? supportingFileName,
  }) async {
    final profile = await fetchStaffProfileBundle(staffId);
    final policy = await getResignationPolicy();
    final roleBased = Map<String, dynamic>.from(
      policy['role_based_notice_periods'] ?? const {},
    );
    final noticePeriod = (roleBased[(profile['role'] ?? '').toString()] as num?)
            ?.toInt() ??
        (policy['default_notice_period'] as num?)?.toInt() ??
        30;

    Map<String, dynamic>? upload;
    if (supportingFile != null || supportingBytes != null) {
      upload = await _uploadManagedFile(
        staffId: staffId,
        file: supportingFile,
        bytes: supportingBytes,
        folder: 'resignations',
        fileName: supportingFileName ??
            'resignation_support_${DateTime.now().millisecondsSinceEpoch}.pdf',
      );
    }

    final inserted = Map<String, dynamic>.from(
      await _supabase
          .from('staff_resignations')
          .insert({
            'staff_id': staffId,
            'resignation_status': 'submitted',
            'approval_status': 'pending',
            'request_date': DateTime.now().toIso8601String().split('T')[0],
            'notice_period_days': noticePeriod,
            'preferred_last_working_date':
                preferredLastWorkingDate.toIso8601String().split('T')[0],
            'resignation_reason': reason,
            'optional_comments': comments,
            'supporting_document_path': upload?['storage_path'],
            'supporting_document_url': '', // Public URL is invalid for private buckets
            'submitted_by': _supabase.auth.currentUser?.id,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .select()
          .single(),
    );

    final clearanceTemplate = await fetchActiveExitClearanceTemplate();
    final templateItems =
        (clearanceTemplate['items'] as List? ?? const []).cast<dynamic>();
    if (templateItems.isNotEmpty) {
      await _supabase.from('staff_exit_clearance_items').insert(
            templateItems.asMap().entries.map((entry) {
              final item = Map<String, dynamic>.from(entry.value as Map);
              return {
                'resignation_id': inserted['id'],
                'item_name': (item['item_name'] ?? '').toString(),
                'sort_order':
                    (item['sort_order'] as num?)?.toInt() ?? entry.key,
              };
            }).toList(),
          );
    }

    await _notifications.notifyAdmins(
      title: 'Resignation Submitted',
      message:
          '${(profile['full_name'] ?? 'Staff').toString()} submitted a resignation request.',
      type: 'hr_resignation',
    );

    await _audit.logAction(
      actionType: 'INSERT',
      moduleName: 'STAFF_RESIGNATION',
      recordId: inserted['id']?.toString(),
      newValue: inserted,
      reason: 'Resignation submitted',
    );

    return inserted;
  }

  Future<void> updateResignation({
    required String resignationId,
    required String resignationStatus,
    required String approvalStatus,
    required DateTime? lastWorkingDate,
    String? hrRemarks,
  }) async {
    final row = await _supabase
        .from('staff_resignations')
        .select('staff_id')
        .eq('id', resignationId)
        .single();

    await _supabase.from('staff_resignations').update({
      'resignation_status': resignationStatus,
      'approval_status': approvalStatus,
      'last_working_date': lastWorkingDate?.toIso8601String().split('T')[0],
      'hr_remarks': hrRemarks,
      'approved_by': _supabase.auth.currentUser?.id,
      'approved_at': approvalStatus == 'approved'
          ? DateTime.now().toIso8601String()
          : null,
      'updated_at': DateTime.now().toIso8601String(),
    }).eq('id', resignationId);

    if (approvalStatus == 'approved') {
      await _supabase.from('staff_hr_profiles').upsert({
        'staff_id': row['staff_id'],
        'employment_status': 'notice_period',
        'updated_at': DateTime.now().toIso8601String(),
      });
    }

    await _audit.logAction(
      actionType: 'UPDATE',
      moduleName: 'STAFF_RESIGNATION',
      recordId: resignationId,
      newValue: {
        'resignation_status': resignationStatus,
        'approval_status': approvalStatus,
        'last_working_date': lastWorkingDate?.toIso8601String().split('T')[0],
      },
      reason: 'Updated resignation workflow',
    );
  }

  Future<void> updateExitClearanceItem({
    required String itemId,
    required String status,
    String? remarks,
  }) async {
    await _supabase.from('staff_exit_clearance_items').update({
      'item_status': status,
      'remarks': remarks,
      'completed_by':
          status == 'completed' ? _supabase.auth.currentUser?.id : null,
      'completed_at':
          status == 'completed' ? DateTime.now().toIso8601String() : null,
      'updated_at': DateTime.now().toIso8601String(),
    }).eq('id', itemId);
  }

  Future<List<Map<String, dynamic>>> fetchAppraisals({
    String? staffId,
  }) async {
    var query = _supabase.from('staff_appraisals').select();
    if (staffId != null && staffId.trim().isNotEmpty) {
      query = query.eq('staff_id', staffId);
    }
    final response = await query.order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(response);
  }

  Future<List<Map<String, dynamic>>> fetchIncrementHistory(
    String staffId,
  ) async {
    final response = await _supabase
        .from('staff_increment_history')
        .select()
        .eq('staff_id', staffId)
        .order('effective_date', ascending: false);
    return List<Map<String, dynamic>>.from(response);
  }

  Future<Map<String, dynamic>> saveAppraisal({
    String? appraisalId,
    required String staffId,
    required DateTime startDate,
    required DateTime endDate,
    required List<Map<String, dynamic>> criteriaScores,
    String? remarks,
    DateTime? effectiveDate,
  }) async {
    final bundle = await fetchStaffProfileBundle(staffId);
    final config = await getAppraisalConfig();
    final bands = (config['score_bands'] as List? ?? const [])
        .cast<dynamic>()
        .map((band) => Map<String, dynamic>.from(band as Map))
        .toList()
      ..sort(
        (a, b) => ((b['min_score'] as num?)?.toDouble() ?? 0).compareTo(
          (a['min_score'] as num?)?.toDouble() ?? 0,
        ),
      );

    var totalScore = 0.0;
    var maxScore = 0.0;
    for (final entry in criteriaScores) {
      totalScore += (entry['score'] as num?)?.toDouble() ?? 0;
      maxScore += (entry['max_score'] as num?)?.toDouble() ?? 0;
    }

    var recommendedPct = 0.0;
    for (final band in bands) {
      if (totalScore >= ((band['min_score'] as num?)?.toDouble() ?? 0)) {
        recommendedPct = (band['increment_pct'] as num?)?.toDouble() ?? 0;
        break;
      }
    }

    final currentSalary = (bundle['basic_salary'] as num?)?.toDouble() ?? 0;
    final incrementAmount = currentSalary * recommendedPct / 100;

    final payload = {
      'staff_id': staffId,
      'appraisal_period_start': startDate.toIso8601String().split('T')[0],
      'appraisal_period_end': endDate.toIso8601String().split('T')[0],
      'criteria_scores': criteriaScores,
      'total_score': totalScore,
      'max_score': maxScore,
      'recommended_increment_pct': recommendedPct,
      'recommended_increment_amount': incrementAmount,
      'effective_date': effectiveDate?.toIso8601String().split('T')[0] ??
          DateTime(DateTime.now().year, DateTime.now().month, 1)
              .toIso8601String()
              .split('T')[0],
      'remarks': remarks,
      'reviewer_id': _supabase.auth.currentUser?.id,
      'updated_at': DateTime.now().toIso8601String(),
    };

    final saved = appraisalId == null
        ? await _supabase
            .from('staff_appraisals')
            .insert({
              ...payload,
              'appraisal_status': 'submitted',
              'approval_status': 'pending',
            })
            .select()
            .single()
        : await _supabase
            .from('staff_appraisals')
            .update(payload)
            .eq('id', appraisalId)
            .select()
            .single();

    await _audit.logAction(
      actionType: appraisalId == null ? 'INSERT' : 'UPDATE',
      moduleName: 'STAFF_APPRAISAL',
      recordId: saved['id']?.toString(),
      newValue: {
        'staff_id': staffId,
        'total_score': totalScore,
        'recommended_increment_pct': recommendedPct,
      },
      reason: 'Saved appraisal record',
    );

    return Map<String, dynamic>.from(saved);
  }

  Future<Map<String, dynamic>> approveAppraisalAndIncrement(
    String appraisalId,
  ) async {
    final appraisal = await _supabase
        .from('staff_appraisals')
        .select()
        .eq('id', appraisalId)
        .single();
    final staffId = appraisal['staff_id'].toString();
    final bundle = await fetchStaffProfileBundle(staffId);
    final hrProfile = Map<String, dynamic>.from(bundle['hr_profile'] ?? const {});
    final previousSalary = (bundle['basic_salary'] as num?)?.toDouble() ?? 0;
    final incrementAmount =
        (appraisal['recommended_increment_amount'] as num?)?.toDouble() ?? 0;
    final incrementPercent =
        (appraisal['recommended_increment_pct'] as num?)?.toDouble() ?? 0;
    final newSalary = previousSalary + incrementAmount;
    final effectiveDate = (appraisal['effective_date'] ?? '').toString();

    await _supabase.from('profiles').update({
      'basic_salary': newSalary,
    }).eq('id', staffId);

    await _supabase.from('staff_appraisals').update({
      'appraisal_status': 'approved',
      'approval_status': 'approved',
      'approved_by': _supabase.auth.currentUser?.id,
      'approved_at': DateTime.now().toIso8601String(),
      'updated_at': DateTime.now().toIso8601String(),
    }).eq('id', appraisalId);

    final template = await fetchDefaultTemplate('increment_letter');
    final school = await _schoolSettingsService.fetchSettings();
    final variables = _buildTemplateVariables(
      bundle: bundle,
      hrProfile: hrProfile,
      schoolName: school.schoolName,
      effectiveDate: _safeDateString(effectiveDate),
      salaryText: _currency(newSalary),
    );
    final body = _renderTemplate(
      (template?['template_body'] ?? '').toString(),
      variables,
    );

    final file = await _pdfService.generateOfficialLetter(
      school: school,
      title: (template?['template_subject'] ?? 'Increment Letter').toString(),
      recipientName: (bundle['full_name'] ?? 'Staff').toString(),
      subject: (template?['header_text'] ?? 'Increment Letter').toString(),
      body: body,
      detailRows: {
        'Previous Salary': _currency(previousSalary),
        'Increment %': '${incrementPercent.toStringAsFixed(2)}%',
        'Increment Amount': _currency(incrementAmount),
        'Revised Salary': _currency(newSalary),
        'Effective Date': _safeDateString(effectiveDate),
      },
      footerNote: (template?['footer_text'] ?? school.schoolName).toString(),
      filePrefix: 'increment_letter',
    );

    final upload = await _uploadManagedFile(
      staffId: staffId,
      file: file,
      folder: 'increments',
      fileName: 'increment_letter_${DateTime.now().millisecondsSinceEpoch}.pdf',
    );

    final doc = Map<String, dynamic>.from(
      await _supabase
          .from('staff_documents')
          .insert({
            'staff_id': staffId,
            'document_type': 'increment_letter',
            'title':
                'Increment Letter - ${(bundle['full_name'] ?? 'Staff').toString()}',
            'storage_path': upload['storage_path'],
            'public_url': upload['public_url'],
            'template_id': template?['id'],
            'generated_by': _supabase.auth.currentUser?.id,
            'metadata': {
              'previous_salary': previousSalary,
              'new_salary': newSalary,
              'effective_date': effectiveDate,
            },
          })
          .select()
          .single(),
    );

    final existingHistory = await _supabase
        .from('staff_increment_history')
        .select('id')
        .eq('appraisal_id', appraisalId)
        .maybeSingle();

    Map<String, dynamic> history;
    if (existingHistory == null) {
      history = Map<String, dynamic>.from(
        await _supabase
            .from('staff_increment_history')
            .insert({
              'staff_id': staffId,
              'appraisal_id': appraisalId,
              'previous_salary': previousSalary,
              'increment_percent': incrementPercent,
              'increment_amount': incrementAmount,
              'new_salary': newSalary,
              'effective_date': effectiveDate,
              'status': 'approved',
              'letter_document_id': doc['id'],
              'approved_by': _supabase.auth.currentUser?.id,
              'approved_at': DateTime.now().toIso8601String(),
              'metadata': {
                'generated_document_url': upload['public_url'],
              },
            })
            .select()
            .single(),
      );
    } else {
      history = Map<String, dynamic>.from(
        await _supabase
            .from('staff_increment_history')
            .update({
              'previous_salary': previousSalary,
              'increment_percent': incrementPercent,
              'increment_amount': incrementAmount,
              'new_salary': newSalary,
              'effective_date': effectiveDate,
              'status': 'approved',
              'letter_document_id': doc['id'],
              'approved_by': _supabase.auth.currentUser?.id,
              'approved_at': DateTime.now().toIso8601String(),
              'metadata': {
                'generated_document_url': upload['public_url'],
              },
            })
            .eq('id', existingHistory['id'])
            .select()
            .single(),
      );
    }

    await _notifications.notifyUser(
      userId: staffId,
      title: 'Increment Approved',
      message:
          'Your salary revision has been approved. Revised salary: ${_currency(newSalary)}.',
      type: 'hr_increment',
    );

    await _audit.logAction(
      actionType: 'APPROVE',
      moduleName: 'STAFF_INCREMENT',
      recordId: history['id']?.toString(),
      newValue: {
        'staff_id': staffId,
        'new_salary': newSalary,
        'effective_date': effectiveDate,
      },
      reason: 'Approved increment from appraisal',
    );

    return {
      'history': history,
      'document': doc,
    };
  }

  Future<Map<String, dynamic>> _getSystemSetting(
    String id,
    Map<String, dynamic> defaults,
  ) async {
    final response = await _supabase
        .from('system_settings')
        .select('value')
        .eq('id', id)
        .maybeSingle();
    final value = response?['value'];
    if (value is Map<String, dynamic>) {
      return _mergeMaps(defaults, value);
    }
    if (value is Map) {
      return _mergeMaps(defaults, Map<String, dynamic>.from(value));
    }
    return Map<String, dynamic>.from(defaults);
  }

  Map<String, dynamic> _mergeMaps(
    Map<String, dynamic> defaults,
    Map<String, dynamic> current,
  ) {
    final merged = <String, dynamic>{...defaults};
    for (final entry in current.entries) {
      final existing = merged[entry.key];
      if (existing is Map<String, dynamic> && entry.value is Map) {
        merged[entry.key] = _mergeMaps(
          existing,
          Map<String, dynamic>.from(entry.value as Map),
        );
      } else {
        merged[entry.key] = entry.value;
      }
    }
    return merged;
  }

  Map<String, String> _buildTemplateVariables({
    required Map<String, dynamic> bundle,
    required Map<String, dynamic> hrProfile,
    required String schoolName,
    required String effectiveDate,
    required String salaryText,
  }) {
    return {
      '{{staff_name}}': (bundle['full_name'] ?? 'Staff').toString(),
      '{{designation}}': (hrProfile['official_designation'] ??
              bundle['position'] ??
              _humanizeRole((bundle['role'] ?? '').toString()))
          .toString(),
      '{{joining_date}}': _safeDateString(
        bundle['date_of_joining'],
        fallback: 'Not Provided',
      ),
      '{{salary}}': salaryText,
      '{{probation_period}}':
          '${(hrProfile['probation_period_months'] as num?)?.toInt() ?? 6} months',
      '{{notice_period}}':
          '${(hrProfile['notice_period_days'] as num?)?.toInt() ?? 30} days',
      '{{school_name}}': schoolName,
      '{{effective_date}}': effectiveDate,
    };
  }

  String _renderTemplate(String template, Map<String, String> variables) {
    var rendered = template;
    for (final entry in variables.entries) {
      rendered = rendered.replaceAll(entry.key, entry.value);
    }
    return rendered;
  }

  Future<Map<String, dynamic>> _uploadManagedFile({
    required String staffId,
    required String fileName,
    required String folder,
    File? file,
    Uint8List? bytes,
  }) async {
    final storagePath = '$staffId/$folder/$fileName';
    if (bytes != null) {
      await _supabase.storage
          .from('staff-documents')
          .uploadBinary(
            storagePath,
            bytes,
            fileOptions: const FileOptions(upsert: true),
          );
    } else if (file != null) {
      await _supabase.storage
          .from('staff-documents')
          .upload(
            storagePath,
            file,
            fileOptions: const FileOptions(upsert: true),
          );
    } else {
      throw Exception('No file content supplied for upload.');
    }

    return {
      'storage_path': storagePath,
      'public_url': '', // Public URL is no longer valid for private buckets
    };
  }

  String _humanizeRole(String role) {
    if (role.trim().isEmpty) return 'Staff';
    return role
        .split('_')
        .where((part) => part.trim().isNotEmpty)
        .map(
          (part) => part[0].toUpperCase() + part.substring(1).toLowerCase(),
        )
        .join(' ');
  }

  String _safeDateString(dynamic raw, {String fallback = 'N/A'}) {
    if (raw == null) return fallback;
    final value = raw.toString().trim();
    if (value.isEmpty) return fallback;
    try {
      return DateFormat('dd MMM yyyy').format(DateTime.parse(value));
    } catch (_) {
      return value;
    }
  }

  String _currency(double value) {
    return 'Rs. ${value.toStringAsFixed(0)}';
  }
}

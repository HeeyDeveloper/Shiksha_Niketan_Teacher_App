import 'dart:convert';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'auth_service.dart';
import 'package:http/http.dart' as http;


class WhatsAppService {
  final _supabase = Supabase.instance.client;

  Future<bool> sendSalaryAlert({
    String? staffId,
    String? userId,
    String? salaryId,
    String? teacherName,
    required String month,
    required String amount,
    String? pdfUrl,
  }) async {
    final targetId = staffId ?? userId;
    if (targetId == null) throw Exception('Staff ID or User ID required');

    return _callUltraBypass('salary_approved', {
      'staff_id': targetId,
      'month': month,
      'amount': amount,
      'pdf_url': pdfUrl,
      'salary_id': salaryId,
    });
  }

  Future<bool> sendFeeReceipt({
    required String studentId,
    required String amountPaid,
    required String remainingBalance,
    String? pdfUrl,
    String? paymentId,
  }) async {
    return _callUltraBypass('fee_payment_received', {
      'student_id': studentId,
      'amount_paid': amountPaid,
      'remaining_balance': remainingBalance,
      'pdf_url': pdfUrl,
      'payment_id': paymentId,
    });
  }

  Future<bool> sendNewChargeAlert({
    required String studentId,
    required String purpose,
    required String month,
    required String amount,
    required String balance,
    String? pdfUrl,
  }) async {
    return _callUltraBypass('new_fee_charge_alert', {
      'student_id': studentId,
      'purpose': purpose,
      'month': month,
      'amount': amount,
      'balance': balance,
      'pdf_url': pdfUrl,
    });
  }

  Future<bool> sendEnrollmentUpdate({
    required String studentId,
    required String admissionNo,
    required String className,
    required String academicYear,
    required String enrollmentDate,
  }) async {
    return _callUltraBypass('enrollment_update', {
      'student_id': studentId,
      'admission_no': admissionNo,
      'class_name': className,
      'academic_year': academicYear,
      'enrollment_date': enrollmentDate,
    });
  }

  Future<bool> sendLeaveNotification({
    required String staffId,
    required String fromDate,
    required String toDate,
    required String status,
  }) async {
    return _callUltraBypass('leave_approval_notification', {
      'staff_id': staffId,
      'from_date': fromDate,
      'to_date': toDate,
      'status': status,
    });
  }

  Future<bool> sendStaffOnboarding({
    required String staffId,
    required String staffName,
    required String schoolName,
    required String designation,
    required String joiningDate,
    required String pdfUrl,
    required String templateName,
    required String templateId,
    required String provider,
    int retryCount = 0,
  }) async {
    return _callUltraBypass('staff_onboarding_appointment', {
      'staff_id': staffId,
      'staff_name': staffName,
      'school_name': schoolName,
      'designation': designation,
      'joining_date': joiningDate,
      'pdf_url': pdfUrl,
      'template_name': templateName,
      'template_id': templateId,
      'provider': provider,
      'retry_count': retryCount,
    });
  }

  Future<bool> sendClosureAlert({
    required String closureDate,
    required String reason,
    required String resumeDate,
    required String toPhone,
    String? attachmentUrl,
    String? attachmentType,
  }) async {
    return _callUltraBypass('system_alert_notification_parent', {
      'closure_date': closureDate,
      'reason': reason,
      'resume_date': resumeDate,
      'to_phone': toPhone,
      if (attachmentUrl != null) ...{
        // Feature: Media Alignment - system_alert_notification_parent template expects DOCUMENT (pdf_url)
        // Match template definition specifically for this action.
        'pdf_url': attachmentUrl,
      },
    });
  }

  Future<bool> sendNotification({
    String? toPhone,
    String? userId,
    required String message,
    String? action,
    String? attachmentUrl,
    String? attachmentType,
    Map<String, dynamic>? extraData,
  }) async {
    String? targetPhone = toPhone;
    if (targetPhone == null && userId != null) {
      try {
        final profile = await _supabase.from('profiles').select('phone').eq('id', userId).maybeSingle();
        targetPhone = profile?['phone'];
      } catch (e) {
        debugPrint('WhatsApp Phone Lookup Error: $e');
      }
    }

    if (targetPhone == null) {
      debugPrint('WhatsApp Error: No phone number available for notification');
      return false;
    }

    return _callUltraBypass(action ?? 'system_alert', {
      'to_phone': targetPhone,
      'message': message,
      if (attachmentUrl != null) ...{
        // Parent Announcement template expects DOCUMENT (pdf_url)
        if (action == 'system_parent_announcement' || attachmentType == 'pdf' || attachmentUrl.toLowerCase().endsWith('.pdf'))
          'pdf_url': attachmentUrl
        else
          'image_url': attachmentUrl,
      },
      ...?extraData,
    });
  }

  Future<bool> sendFeeDueReminder({
    required String studentId,
    required String dueAmount,
    required String monthLabel,
    String? toPhone,
    String? pdfUrl,
    String? headerText,
  }) async {
    // Unified template for fee reminders
    const action = 'fee_due_reminder';

    return _callUltraBypass(action, {
      'student_id': studentId,
      'due_amount': dueAmount,
      'month_label': monthLabel,
      if (toPhone != null) 'to_phone': toPhone,
      if (pdfUrl != null) 'pdf_url': pdfUrl,
      if (headerText != null) 'header_text': headerText,
      'message': 'Fee Reminder: $dueAmount is due for $monthLabel. Please clear it at the earliest.',
    });
  }

  Future<bool> sendSystemAnnouncement({
    required String schoolName,
    required String headerText,
    required String message,
    required String toPhone,
    String? pdfUrl,
    String? imageUrl,
  }) async {
    return _callUltraBypass('system_parent_announcement', {
      'school_name': schoolName,
      'header_text': headerText,
      'message': message,
      'to_phone': toPhone,
      if (pdfUrl != null) 'pdf_url': pdfUrl,
      if (imageUrl != null) 'image_url': imageUrl,
    });
  }

  // Bulk / quick fee reminder without PDF — uses fee_statement_notification template (no DOCUMENT header required)
  Future<bool> sendFeeStatement({
    required String studentId,
    required String dueAmount,
    required String monthLabel,
    String? toPhone,
  }) async {
    return _callUltraBypass('fee_statement_notification', {
      'student_id': studentId,
      'due_amount': dueAmount,
      'month_label': monthLabel,
      'month': monthLabel,
      if (toPhone != null) 'to_phone': toPhone,
    });
  }

  // Student promotion alert — uses dedicated student_promotion_alert template (5 body params)
  Future<bool> sendStudentPromotionAlert({
    required String studentId,
    required String studentName,
    required String academicYear,
    required String className,
    required String feeDetails,
    required String totalAmount,
    String? toPhone,
  }) async {
    return _callUltraBypass('student_promotion_alert', {
      'student_id': studentId,
      'student_name': studentName,
      'academic_year': academicYear,
      'class_name': className,
      'fee_details': feeDetails,
      'total_amount': totalAmount,
      if (toPhone != null) 'to_phone': toPhone,
    });
  }

  Future<bool> _callUltraBypass(String action, Map<String, dynamic> data, {bool isRetry = false}) async {
    try {
      // Feature: 24/7 Automation - Use Stateless Authorization
      // Using the Project Anon Key ensures notifications work 24/7 without session dependency.
      // This solves the 401 "Invalid JWT" identity issues for background tasks.
      debugPrint('WhatsApp [$action] Invoke starting (Stateless)...');
      
      final Map<String, dynamic> enrichedData = {...data};
      if (data.containsKey('to_phone')) enrichedData['phone'] = data['to_phone'];
      if (data.containsKey('phone')) enrichedData['to_phone'] = data['phone'];

      final supabaseUrl = (dotenv.env['SUPABASE_URL'] ?? '').trim();
      final anonKey = (dotenv.env['SUPABASE_ANON_KEY'] ?? '').trim();
      
      // Clean URL (remove trailing slash)
      final baseUrl = supabaseUrl.endsWith('/') ? supabaseUrl.substring(0, supabaseUrl.length - 1) : supabaseUrl;
      final url = Uri.parse('$baseUrl/functions/v1/whatsapp-manager');
      
      debugPrint('WhatsApp [$action] POST to $url');

      final response = await http.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $anonKey', // Stateless Auth
          'apikey': anonKey,
        },
        body: jsonEncode({
          'action': action,
          'languageCode': 'en',
          ...enrichedData,
        }),
      ).timeout(const Duration(seconds: 30));

      final int statusCode = response.statusCode;

      if (statusCode >= 400) {
        debugPrint('WhatsApp [$action] Error (${statusCode}): ${response.body}');
        
        // Final fallback: If even Anon key 401s, it's a project config issue.
        if (statusCode == 401 && !isRetry) {
          debugPrint('WhatsApp [$action] 401. Performing hard recovery fallback...');
          await Future.delayed(const Duration(seconds: 3));
          await AuthService().refreshSessionOrLogin(forceClear: true, force: true);
          return _callUltraBypass(action, data, isRetry: true);
        }
      } else {
        debugPrint('WhatsApp [$action] Success: $statusCode | Response: ${response.body}');
      }

      if (statusCode == 200 || statusCode == 201) {
        final dynamic responseJson = jsonDecode(response.body);
        if (responseJson is Map) {
           return responseJson['success'] ?? true; 
        }
        return true;
      }
      
      return false;
    } catch (e) {
      debugPrint('WhatsApp Stateless Error: $e');
      return false;
    }
  }

  Future<void> broadcastToAdmins({required String message}) async {
    try {
      final admins = await _supabase.from('profiles').select('id').eq('role', 'admin');
      if (admins.isNotEmpty) {
        for (final admin in admins) {
          await sendNotification(userId: admin['id'], message: message);
        }
      }
    } catch (e) {
      debugPrint('WhatsApp Broadcast Error: $e');
    }
  }

  Future<bool> sendMonthlyStatement({
    required String studentId,
    required String studentName,
    required String month,
    required String billed,
    required String paid,
    required String outstanding,
    required String? pdfUrl,
  }) async {
    return _callUltraBypass('fee_statement_notification', {
      'student_id': studentId,
      'studentName': studentName,
      'month': month,
      'total_billed': billed,
      'total_paid': paid,
      'net_balance': outstanding,
      'pdf_url': pdfUrl,
    });
  }
}

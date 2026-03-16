import 'package:supabase_flutter/supabase_flutter.dart';
import 'whatsapp_service.dart';
import 'package:intl/intl.dart';
import '../repositories/audit_log_repository.dart';

class FeeService {
  final _supabase = Supabase.instance.client;

  Future<void> generateMonthlyFees(String academicYearId, DateTime monthDate) async {
    // 1. Get all active students for this academic year
    final students = await _supabase
        .from('student_academic_records')
        .select('student_id, class_name')
        .eq('academic_year_id', academicYearId)
        .eq('status', 'active');

    for (var record in students) {
      final studentId = record['student_id'];
      final className = record['class_name'];

      // 2. Fetch charges for this class
      final charges = await _supabase
          .from('charges_panel')
          .select('fee_type, amount')
          .eq('class_name', className)
          .eq('academic_year_id', academicYearId);

      double totalAmount = 0;
      for (var charge in charges) {
        totalAmount += (charge['amount'] as num).toDouble();
      }

      // 3. Create invoice
      await _supabase.from('fee_invoices').upsert({
        'student_id': studentId,
        'academic_year_id': academicYearId,
        'month_year': DateTime(monthDate.year, monthDate.month, 1).toIso8601String(),
        'total_amount': totalAmount,
        'due_amount': totalAmount,
        'status': 'unpaid',
      });

      // 4. Send WhatsApp Notification
      try {
        final String monthName = DateFormat('MMMM yyyy').format(monthDate);
        await WhatsAppService().sendNewChargeAlert(
          studentId: studentId,
          purpose: 'Monthly School Fees',
          month: monthName,
          amount: '₹${totalAmount.toStringAsFixed(2)}',
          balance: '₹${totalAmount.toStringAsFixed(2)}', // Total balance might be more, but for now...
        );
      } catch (e) {
        // Log error but don't stop generation
      }
    }

    // Log the bulk generation
    await AuditLogRepository().logAction(
      actionType: 'BULK_GENERATE_FEES',
      moduleName: 'FEE_SERVICE',
      recordId: academicYearId,
      reason: 'Bulk monthly fee generation for ${DateFormat('MMMM yyyy').format(monthDate)}',
    );
  }
}

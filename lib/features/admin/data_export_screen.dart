import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import '../../data/services/export_service.dart';

/// Screen that allows exporting fee, attendance, salary, and student data to CSV.
class DataExportScreen extends StatefulWidget {
  const DataExportScreen({super.key});

  @override
  State<DataExportScreen> createState() => _DataExportScreenState();
}

class _DataExportScreenState extends State<DataExportScreen> {
  final _supabase = Supabase.instance.client;
  final _exportService = ExportService();
  bool _isExporting = false;
  String _exportingLabel = '';

  Future<void> _exportWithFeedback(String label, Future<void> Function() exporter) async {
    setState(() {
      _isExporting = true;
      _exportingLabel = label;
    });
    try {
      await exporter();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$label exported successfully!'), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Export failed: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _exportFeeReport() async {
    final payments = await _supabase.from('fee_payments')
        .select('amount_paid, payment_date, payment_mode, receipt_no, description, collected_by_name, students(full_name)')
        .order('payment_date', ascending: false);
    if (payments.isEmpty) throw Exception('No fee records found');
    await _exportService.exportToCsv(
      filename: 'Fee_Report_${DateFormat('yyyyMMdd').format(DateTime.now())}',
      headers: ['Student Name', 'Amount Paid', 'Payment Date', 'Mode', 'Receipt No.', 'Description', 'Collected By'],
      rows: payments.map((p) => [
        (p['students'] as Map?)?['full_name'] ?? '',
        p['amount_paid'] ?? 0,
        p['payment_date'] ?? '',
        p['payment_mode'] ?? '',
        p['receipt_no'] ?? '',
        p['description'] ?? '',
        p['collected_by_name'] ?? '',
      ]).toList(),
    );
  }

  Future<void> _exportAttendance() async {
    // Get the active academic year
    final activeYear = await _supabase.from('academic_years')
        .select('id, year_name')
        .eq('is_active', true)
        .maybeSingle();
    if (activeYear == null) throw Exception('No active academic year found');
    final yearId = activeYear['id'];
    final yearLabel = activeYear['year_name'] ?? 'Year';

    // Exclude admin users from attendance export
    final nonAdminProfiles = await _supabase.from('profiles')
        .select('id')
        .neq('role', 'admin');
    final nonAdminIds = nonAdminProfiles.map((p) => p['id'] as String).toList();
    if (nonAdminIds.isEmpty) throw Exception('No staff found');

    final records = await _supabase.from('attendance')
        .select('date, check_in, check_out, status, worked_hours, remarks, leave_type, profiles!attendance_user_id_fkey(full_name)')
        .eq('academic_year_id', yearId)
        .inFilter('user_id', nonAdminIds)
        .order('date', ascending: false);
    if (records.isEmpty) throw Exception('No attendance records found for $yearLabel');
    await _exportService.exportToCsv(
      filename: 'Attendance_${yearLabel.replaceAll(' ', '_')}_${DateFormat('yyyyMMdd').format(DateTime.now())}',
      headers: ['Employee Name', 'Date', 'Check In', 'Check Out', 'Status', 'Hours Worked', 'Remarks'],
      rows: records.map((r) {
        final leaveType = r['leave_type'] as String?;
        final rawStatus = r['status'] as String? ?? '';
        final String displayStatus;
        if (leaveType != null && leaveType.isNotEmpty) {
          displayStatus = 'On Leave (${leaveType.replaceAll('_', ' ')})';
        } else if (rawStatus == 'absent') {
          displayStatus = 'Absent';
        } else if (rawStatus == 'late') {
          displayStatus = 'Present (Late)';
        } else if (rawStatus == 'half_day') {
          displayStatus = 'Half Day';
        } else if (rawStatus == 'present') {
          displayStatus = 'Present';
        } else {
          displayStatus = rawStatus;
        }
        return [
          (r['profiles'] as Map?)?['full_name'] ?? '',
          r['date'] ?? '',
          r['check_in'] ?? '',
          r['check_out'] ?? '',
          displayStatus,
          r['worked_hours'] ?? '',
          r['remarks'] ?? '',
        ];
      }).toList(),
    );
  }


  Future<void> _exportSalary() async {
    final slips = await _supabase.from('salary_slips')
        .select('start_date, end_date, total_earnings, total_deductions, net_pay, profiles(full_name)')
        .order('start_date', ascending: false);
    if (slips.isEmpty) throw Exception('No salary records found');
    await _exportService.exportToCsv(
      filename: 'Salary_Report_${DateFormat('yyyyMMdd').format(DateTime.now())}',
      headers: ['Employee Name', 'Total Earnings', 'Total Deductions', 'Net Pay', 'Period Start', 'Period End'],
      rows: slips.map((s) => [
        (s['profiles'] as Map?)?['full_name'] ?? '',
        s['total_earnings'] ?? 0,
        s['total_deductions'] ?? 0,
        s['net_pay'] ?? 0,
        s['start_date'] ?? '',
        s['end_date'] ?? '',
      ]).toList(),
    );
  }

  Future<void> _exportStudents() async {
    final students = await _supabase.from('students')
        .select('full_name, father_name, mother_name, contact_no, address, student_academic_records(class_name, academic_years!inner(is_active))')
        .eq('student_academic_records.academic_years.is_active', true)
        .order('full_name');
    if (students.isEmpty) throw Exception('No student records found');
    await _exportService.exportToCsv(
      filename: 'Student_Directory_${DateFormat('yyyyMMdd').format(DateTime.now())}',
      headers: ['Full Name', 'Class', 'Father Name', 'Mother Name', 'Contact', 'Address'],
      rows: students.map((s) {
        final records = s['student_academic_records'] as List?;
        final className = records?.isNotEmpty == true ? (records!.first['class_name'] ?? '') : '';
        return [
          s['full_name'] ?? '',
          className,
          s['father_name'] ?? '',
          s['mother_name'] ?? '',
          s['contact_no'] ?? '',
          s['address'] ?? '',
        ];
      }).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Text('Export Data', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
      ),
      body: _isExporting
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 24),
                  Text('Exporting $_exportingLabel...', style: GoogleFonts.outfit(fontSize: 16)),
                ],
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  'Export your data to CSV files',
                  style: GoogleFonts.outfit(
                    fontSize: 14,
                    color: isDark ? Colors.white38 : Colors.black45,
                  ),
                ),
                const SizedBox(height: 24),
                _buildExportCard(
                  title: 'Fee Reports',
                  subtitle: 'All fee payment records with student name, amount, mode',
                  icon: Icons.payments_rounded,
                  color: Colors.greenAccent,
                  isDark: isDark,
                  onTap: () => _exportWithFeedback('Fee Reports', _exportFeeReport),
                ),
                _buildExportCard(
                  title: 'Attendance Records',
                  subtitle: 'Full year staff attendance with check-in/out times',
                  icon: Icons.fingerprint_rounded,
                  color: Colors.blueAccent,
                  isDark: isDark,
                  onTap: () => _exportWithFeedback('Attendance', _exportAttendance),
                ),
                _buildExportCard(
                  title: 'Salary Data',
                  subtitle: 'All salary slips with pay breakdown',
                  icon: Icons.account_balance_wallet_rounded,
                  color: Colors.orangeAccent,
                  isDark: isDark,
                  onTap: () => _exportWithFeedback('Salary Data', _exportSalary),
                ),
                _buildExportCard(
                  title: 'Student Directory',
                  subtitle: 'Complete student list with class and contact info',
                  icon: Icons.school_rounded,
                  color: Colors.purpleAccent,
                  isDark: isDark,
                  onTap: () => _exportWithFeedback('Student Directory', _exportStudents),
                ),
                const SizedBox(height: 32),
                Center(
                  child: Text(
                    'Files will be exported in .xlsx format',
                    style: GoogleFonts.outfit(
                      fontSize: 11,
                      color: isDark ? Colors.white24 : Colors.black26,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildExportCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.03) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.06) : Colors.black.withValues(alpha: 0.05),
        ),
        boxShadow: isDark ? [] : [
          BoxShadow(
            color: color.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        leading: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Icon(icon, color: color, size: 22),
        ),
        title: Text(
          title, 
          style: GoogleFonts.outfit(
            fontWeight: FontWeight.bold, 
            fontSize: 16,
            color: isDark ? Colors.white : Colors.black87,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
            subtitle, 
            style: GoogleFonts.outfit(
              fontSize: 12, 
              color: isDark ? Colors.white38 : Colors.black54,
              height: 1.2,
            ),
          ),
        ),
        trailing: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.08),
            shape: BoxShape.circle,
          ),
          child: Icon(Icons.file_download_outlined, color: color, size: 18),
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        onTap: onTap,
      ),
    );
  }
}

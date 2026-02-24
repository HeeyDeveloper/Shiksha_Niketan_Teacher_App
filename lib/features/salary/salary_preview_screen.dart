import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

class SalaryPreviewScreen extends StatefulWidget {
  const SalaryPreviewScreen({super.key});

  @override
  State<SalaryPreviewScreen> createState() => _SalaryPreviewScreenState();
}

class _SalaryPreviewScreenState extends State<SalaryPreviewScreen> {
  final _supabase = Supabase.instance.client;
  bool _isLoading = true;
  Map<String, dynamic>? _salaryData;
  String _currentMonth = '';

  @override
  void initState() {
    super.initState();
    _fetchPreviewData();
  }

  Future<void> _fetchPreviewData() async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) return;

      final now = DateTime.now();
      _currentMonth = DateFormat('MMMM yyyy').format(now);
      final monthYearStr = DateTime(now.year, now.month, 1).toIso8601String().split('T')[0];

      final data = await _supabase
          .from('salaries')
          .select()
          .eq('user_id', user.id)
          .eq('month_year', monthYearStr)
          .eq('status', 'pending')
          .maybeSingle();

      setState(() {
        _salaryData = data;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('Error fetching salary preview: $e');
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        title: Text('Smart Salary Preview', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _salaryData == null
              ? _buildNoPreview()
              : _buildPreviewContent(primaryColor),
    );
  }

  Widget _buildNoPreview() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.pending_actions_rounded, size: 64, color: Colors.grey.shade300),
          const SizedBox(height: 16),
          Text(
            'No pending salary preview for $_currentMonth',
            style: GoogleFonts.outfit(color: Colors.grey),
          ),
          const SizedBox(height: 8),
          Text(
            'Previews are available once the admin starts payroll.',
            style: GoogleFonts.outfit(color: Colors.grey.shade400, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _buildPreviewContent(Color primaryColor) {
    final metadata = _salaryData!['metadata'] as Map<String, dynamic>? ?? {};
    final netSalary = (_salaryData!['net_salary'] as num?)?.toDouble() ?? 0.0;
    final baseSalary = (_salaryData!['base_salary'] as num?)?.toDouble() ?? 0.0;
    final totalDeductions = (_salaryData!['deductions'] as num?)?.toDouble() ?? 0.0;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSalaryCard(primaryColor, netSalary),
          const SizedBox(height: 32),
          Text('Attendance Breakdown', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 12),
          _buildAttendanceDetails(metadata),
          const SizedBox(height: 32),
          Text('Deductions & Penalties', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.redAccent)),
          const SizedBox(height: 12),
          _buildFinancialDetails(metadata, totalDeductions, baseSalary),
          const SizedBox(height: 32),
          _buildDisputeNote(primaryColor),
        ],
      ),
    );
  }

  Widget _buildSalaryCard(Color primaryColor, double netAmount) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [primaryColor, primaryColor.withBlue(200)]),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: primaryColor.withOpacity(0.3), blurRadius: 15, offset: const Offset(0, 8))],
      ),
      child: Column(
        children: [
          Text('Estimated Net Pay for $_currentMonth', style: GoogleFonts.outfit(color: Colors.white70, fontSize: 13)),
          const SizedBox(height: 8),
          Text(
            '₹${netAmount.toStringAsFixed(2)}',
            style: GoogleFonts.outfit(color: Colors.white, fontSize: 36, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(20)),
            child: Text('PREVIEW STATUS: PENDING', style: GoogleFonts.outfit(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildAttendanceDetails(Map<String, dynamic> meta) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        children: [
          _buildDetailRow('Present Days', '${meta['present_days'] ?? 0}', Icons.check_circle_outline, Colors.green),
          _buildDetailRow('Late Days', '${meta['late_days'] ?? 0}', Icons.access_time_rounded, Colors.orange),
          _buildDetailRow('Half Days', '${meta['half_days'] ?? 0}', Icons.hourglass_bottom_rounded, Colors.blue),
          _buildDetailRow('Absent Days', '${meta['absent_days'] ?? 0}', Icons.cancel_outlined, Colors.red),
          if ((meta['sandwich_days'] ?? 0) > 0)
            _buildDetailRow('Sandwich Rule Days', '${meta['sandwich_days']}', Icons.layers_outlined, Colors.purple),
        ],
      ),
    );
  }

  Widget _buildFinancialDetails(Map<String, dynamic> meta, double totalDeductions, double baseSalary) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.red.withOpacity(0.02),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.red.withOpacity(0.1)),
      ),
      child: Column(
        children: [
          _buildFinancialRow('Earned Base Salary', '₹${baseSalary.toStringAsFixed(2)}', Colors.black87),
          const Divider(height: 24),
          _buildFinancialRow('Late Penalties', '- ₹${(meta['late_penalty_applied'] ?? 0.0).toStringAsFixed(2)}', Colors.redAccent),
          _buildFinancialRow('Absent Deductions', '- ₹${(meta['absent_deductions_applied'] ?? 0.0).toStringAsFixed(2)}', Colors.redAccent),
          if ((meta['phone_penalty_applied'] ?? 0.0) > 0)
            _buildFinancialRow('Phone Usage Penalty', '- ₹${meta['phone_penalty_applied'].toStringAsFixed(2)}', Colors.redAccent),
          const Divider(height: 24),
          _buildFinancialRow('Total Deductions', '- ₹${totalDeductions.toStringAsFixed(2)}', Colors.red, isTotal: true),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, IconData icon, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 12),
          Text(label, style: GoogleFonts.outfit(fontSize: 14)),
          const Spacer(),
          Text(value, style: GoogleFonts.outfit(fontSize: 15, fontWeight: FontWeight.bold, color: color)),
        ],
      ),
    );
  }

  Widget _buildFinancialRow(String label, String value, Color color, {bool isTotal = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: GoogleFonts.outfit(fontSize: isTotal ? 15 : 13, fontWeight: isTotal ? FontWeight.bold : FontWeight.normal)),
          Text(value, style: GoogleFonts.outfit(fontSize: isTotal ? 16 : 14, fontWeight: isTotal ? FontWeight.bold : FontWeight.w600, color: color)),
        ],
      ),
    );
  }

  Widget _buildDisputeNote(Color primaryColor) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: primaryColor.withOpacity(0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: primaryColor.withOpacity(0.1)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(Icons.info_outline_rounded, size: 18, color: primaryColor),
              const SizedBox(width: 8),
              Text('Discrepancy in preview?', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: primaryColor)),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'If you find any errors in your presence or deduction counts, please raise an Attendance Correction Request before the month ends.',
            style: GoogleFonts.outfit(fontSize: 12, color: Colors.black54),
          ),
        ],
      ),
    );
  }
}

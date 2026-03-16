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
    final basicSalary = (_salaryData!['base_salary'] as num?)?.toDouble() ?? 0.0;
    final totalDeductions = (_salaryData!['deductions'] as num?)?.toDouble() ?? 0.0;
    final adjustment = (_salaryData!['adjustment_amount'] as num?)?.toDouble() ?? 0.0;
    String? adjustmentRemarks = _salaryData!['adjustment_remarks'] as String?;

    // Cleanup adjustment remarks if they contain raw UUIDs (for existing records)
    if (adjustmentRemarks != null && adjustmentRemarks.contains(': ')) {
      final parts = adjustmentRemarks.split(': ');
      if (parts.last.length > 20) { // Likely a UUID
        adjustmentRemarks = adjustmentRemarks.replaceAll(parts.last, 'Approved Refund');
      }
    }

    final latePenalties = (metadata['late_penalty_applied'] as num?)?.toDouble() ?? 0.0;
    final absentPenalties = (metadata['absent_deductions_applied'] as num?)?.toDouble() ?? 0.0;
    final phonePenalties = (metadata['phone_penalty_applied'] as num?)?.toDouble() ?? 0.0;
    
    final holidayIneligibility = (metadata['holiday_ineligibility_deductions'] as num?)?.toDouble() ?? 0.0;
    final ineligibleHolidaysCount = (metadata['ineligible_holiday_count'] as num?)?.toInt() ?? 0;
    final phoneViolationsCount = (metadata['phone_violations'] as num?)?.toInt() ?? 0;
    
    // Draft adjustments from Admin Gen Salary Form
    final draftEarningsList = (metadata['draft_earnings_list'] as List?)?.cast<Map<String, dynamic>>();
    final draftDeductionsList = (metadata['draft_deductions_list'] as List?)?.cast<Map<String, dynamic>>();

    final draftBonus = (metadata['draft_bonus'] as num?)?.toDouble() ?? 0.0;
    final draftMisc = (metadata['draft_misc'] as num?)?.toDouble() ?? 0.0;
    final draftAdvance = (metadata['draft_advance_recovery'] as num?)?.toDouble() ?? 0.0;

    final brokenDownDeductions = latePenalties + absentPenalties + phonePenalties + holidayIneligibility;
    // Subtract drafts from 'totalDeductions' so they can be shown in their own rows without double-counting
    final otherManualDeductions = (totalDeductions - brokenDownDeductions - draftMisc - draftAdvance).clamp(0.0, double.infinity);

    // Separate additions from deductions for clarity
    final positiveAdjustment = adjustment > 0 ? adjustment : 0.0;
    final negativeAdjustment = adjustment < 0 ? adjustment.abs() : 0.0;
    
    final grossEarnings = basicSalary + positiveAdjustment + (draftEarningsList == null ? draftBonus : 0);
    final actualDeductions = brokenDownDeductions + otherManualDeductions + (draftDeductionsList == null ? (draftMisc + draftAdvance) : 0) + negativeAdjustment;

    // Safety: Calculate if there's any "Hidden" amount not accounted for in metadata but present in net_salary
    final accountedNet = grossEarnings - actualDeductions + 
        (draftEarningsList?.fold(0.0, (s, e) => s! + (e['amount'] as num).toDouble()) ?? 0.0) -
        (draftDeductionsList?.fold(0.0, (s, d) => s! + (d['amount'] as num).toDouble()) ?? 0.0);
    
    // Note: If lists are present, they are authoritative. We prioritize them.
    
    final unaccountedAmount = netSalary - (draftEarningsList != null ? 
        (draftEarningsList.fold<double>(0, (s, e) => s + (e['amount'] as num).toDouble()) - draftDeductionsList!.fold<double>(0, (s, d) => s + (d['amount'] as num).toDouble()))
        : accountedNet);
        
    final internalAdjustment = unaccountedAmount.abs() > 1.0 ? unaccountedAmount : 0.0;
    
    final finalActualDeductions = (draftDeductionsList != null ? draftDeductionsList.fold<double>(0, (s, d) => s + (d['amount'] as num).toDouble()) : actualDeductions) - (internalAdjustment < 0 ? internalAdjustment : 0);
    final finalGrossEarnings = (draftEarningsList != null ? draftEarningsList.fold<double>(0, (s, e) => s + (e['amount'] as num).toDouble()) : grossEarnings) + (internalAdjustment > 0 ? internalAdjustment : 0);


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
          
          // --- Earnings Section ---
          Text('Earnings & Additions', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.green)),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.green.withValues(alpha: 0.02),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.green.withValues(alpha: 0.1)),
            ),
            child: Column(
              children: [
                if (draftEarningsList != null)
                  ...draftEarningsList.map((e) => _buildFinancialRow(e['category'], '+ ₹${(e['amount'] as num).toDouble().toStringAsFixed(2)}', Colors.green))
                else ...[
                  _buildFinancialRow('Earned Base Salary', '₹${basicSalary.toStringAsFixed(2)}', Colors.green),
                  if (positiveAdjustment > 0)
                    _buildFinancialRow(adjustmentRemarks ?? 'Adjustment', '+ ₹${positiveAdjustment.toStringAsFixed(2)}', Colors.green),
                  if (draftBonus > 0)
                    _buildFinancialRow('Bonus / Incentive (Draft)', '+ ₹${draftBonus.toStringAsFixed(2)}', Colors.green),
                ],
                if (internalAdjustment > 1.0)
                  _buildFinancialRow('Additional Manual Earning', '+ ₹${internalAdjustment.toStringAsFixed(2)}', Colors.green),
                const Divider(height: 24),
                _buildFinancialRow('Total Earnings', '₹${finalGrossEarnings.toStringAsFixed(2)}', Colors.green, isTotal: true),
              ],
            ),
          ),
          const SizedBox(height: 32),

          // --- Deductions Section ---
          Text('Deductions & Penalties', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.redAccent)),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.red.withValues(alpha: 0.02),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.red.withValues(alpha: 0.1)),
            ),
            child: Column(
              children: [
                if (draftDeductionsList != null)
                   ...draftDeductionsList.map((d) => _buildFinancialRow(d['category'], '- ₹${(d['amount'] as num).toDouble().toStringAsFixed(2)}', Colors.redAccent))
                else ...[
                  if (latePenalties > 0.01)
                    _buildFinancialRow('Late Penalties', '- ₹${latePenalties.toStringAsFixed(2)}', Colors.redAccent),
                  if (absentPenalties > 0.01)
                    _buildFinancialRow('Absent Deductions', '- ₹${absentPenalties.toStringAsFixed(2)}', Colors.redAccent),
                  if (phonePenalties > 0.01)
                    _buildFinancialRow('Phone Usage Penalty ($phoneViolationsCount)', '- ₹${phonePenalties.toStringAsFixed(2)}', Colors.redAccent),
                  if (holidayIneligibility > 0.01)
                    _buildFinancialRow('Holiday Ineligibility ($ineligibleHolidaysCount)', '- ₹${holidayIneligibility.toStringAsFixed(2)}', Colors.redAccent),
                  if (otherManualDeductions > 0.01)
                    _buildFinancialRow('Other / Manual Deductions', '- ₹${otherManualDeductions.toStringAsFixed(2)}', Colors.redAccent),
                  if (draftAdvance > 0)
                    _buildFinancialRow('Advance Recovery (Draft)', '- ₹${draftAdvance.toStringAsFixed(2)}', Colors.redAccent),
                  if (draftMisc > 0)
                    _buildFinancialRow('Miscellaneous Deduction (Draft)', '- ₹${draftMisc.toStringAsFixed(2)}', Colors.redAccent),
                  if (negativeAdjustment > 0.01)
                    _buildFinancialRow(adjustmentRemarks ?? 'Other Deduction', '- ₹${negativeAdjustment.toStringAsFixed(2)}', Colors.redAccent),
                ],
                if (internalAdjustment < -1.0)
                   _buildFinancialRow('Additional Manual Deduction', '- ₹${internalAdjustment.abs().toStringAsFixed(2)}', Colors.redAccent),
                const Divider(height: 24),
                _buildFinancialRow('Total Deductions', '- ₹${finalActualDeductions.toStringAsFixed(2)}', Colors.red, isTotal: true),
              ],
            ),
          ),
          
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
        gradient: const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Color(0xFFF2A23A),
            Color(0xFFE38FA2),
          ],
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: primaryColor.withValues(alpha: 0.3), blurRadius: 15, offset: const Offset(0, 8))],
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
    final primaryColor = Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFFF2A23A).withValues(alpha: 0.8),
            const Color(0xFFE38FA2).withValues(alpha: 0.8),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: primaryColor.withValues(alpha: 0.1),
            blurRadius: 10,
            offset: const Offset(0, 4),
          )
        ],
      ),
      child: Column(
        children: [
          _buildDetailRow('Present Days', '${meta['present_days'] ?? 0}', Icons.check_circle_outline, Colors.white, Colors.greenAccent),
          _buildDetailRow('Late Days', '${meta['late_days'] ?? 0}', Icons.access_time_rounded, Colors.white, Colors.orangeAccent),
          _buildDetailRow('Half Days', '${meta['half_days'] ?? 0}', Icons.hourglass_bottom_rounded, Colors.white, Colors.blueAccent),
          _buildDetailRow('Absent Days', '${meta['absent_days'] ?? 0}', Icons.cancel_outlined, Colors.white, Colors.redAccent),
          if ((meta['sandwich_days'] ?? 0) > 0)
            _buildDetailRow('Sandwich Rule Days', '${meta['sandwich_days']}', Icons.layers_outlined, Colors.white, Colors.purpleAccent),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, IconData icon, Color labelColor, Color accentColor) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, size: 20, color: accentColor),
          const SizedBox(width: 12),
          Text(label, style: GoogleFonts.outfit(fontSize: 14, color: labelColor.withValues(alpha: 0.9))),
          const Spacer(),
          Text(value, style: GoogleFonts.outfit(fontSize: 15, fontWeight: FontWeight.bold, color: accentColor)),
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
          Expanded(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
              style: GoogleFonts.outfit(
                fontSize: isTotal ? 15 : 13,
                fontWeight: isTotal ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: GoogleFonts.outfit(
              fontSize: isTotal ? 16 : 14,
              fontWeight: isTotal ? FontWeight.bold : FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDisputeNote(Color primaryColor) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: primaryColor.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: primaryColor.withValues(alpha: 0.1)),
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
            style: GoogleFonts.outfit(fontSize: 12, color: Colors.white70),
          ),
        ],
      ),
    );
  }
}

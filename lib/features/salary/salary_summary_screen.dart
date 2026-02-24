import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../data/repositories/salary_repository.dart';

class SalarySummaryScreen extends StatefulWidget {
  const SalarySummaryScreen({super.key});

  @override
  State<SalarySummaryScreen> createState() => _SalarySummaryScreenState();
}

class _SalarySummaryScreenState extends State<SalarySummaryScreen> {
  final _supabase = Supabase.instance.client;

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        title: Text('Financial Overview', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            decoration: BoxDecoration(
              color: primaryColor,
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(24),
                bottomRight: Radius.circular(24),
              ),
            ),
            child: Row(
              children: [
                const Icon(Icons.account_balance_rounded, color: Colors.white70),
                const SizedBox(width: 12),
                Text(
                  'Staff Remuneration Records',
                  style: GoogleFonts.outfit(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500),
                ),
                const Spacer(),
                ElevatedButton.icon(
                  onPressed: _runPayrollCalculation,
                  icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
                  label: const Text('Sync Payroll'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white24,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder(
              future: _supabase.from('profiles').select('*, salaries(*)'),
              builder: (context, snapshot) {
                if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
                final data = snapshot.data as List;
                
                if (data.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.inbox_rounded, size: 64, color: Colors.black12),
                        const SizedBox(height: 16),
                        Text('No records found', style: GoogleFonts.outfit(color: Colors.black26)),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.all(20),
                  itemCount: data.length,
                  itemBuilder: (context, index) {
                    final profile = data[index];
                    final salary = (profile['salaries'] as List).isNotEmpty ? profile['salaries'][0] : null;
                    final isApproved = salary != null && (salary['status'] == 'approved');
                    final metadata = salary != null ? (salary['metadata'] as Map<String, dynamic>?) : null;
                    
                    return Container(
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF160D0B),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      profile['full_name'] ?? 'Staff Member',
                                      style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                                    ),
                                    Text(
                                      'Salary Type: ${profile['salary_type']?.toString().toUpperCase()}',
                                      style: GoogleFonts.outfit(fontSize: 10, color: Colors.white38),
                                    ),
                                  ],
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: isApproved ? Colors.green.withValues(alpha: 0.1) : Colors.orange.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    isApproved ? 'VERIFIED' : 'PENDING APPROVAL',
                                    style: GoogleFonts.outfit(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w900,
                                      color: isApproved ? Colors.green : Colors.orange,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 16),
                              child: Divider(height: 1, color: Colors.white10),
                            ),
                            if (metadata != null) ...[
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceAround,
                                children: [
                                  _buildMiniStat('Present', metadata['present_days']?.toString() ?? '0'),
                                  _buildMiniStat('Late', metadata['late_days']?.toString() ?? '0', color: Colors.redAccent),
                                  _buildMiniStat('Half-Day', metadata['half_days']?.toString() ?? '0', color: Colors.orange),
                                ],
                              ),
                              const SizedBox(height: 20),
                            ],
                            Row(
                              children: [
                                _buildAmountInfo('BASE EARNING', '₹${salary != null ? salary['base_salary'] : '0'}', Colors.white70),
                                const SizedBox(width: 40),
                                _buildAmountInfo('DEDUCTIONS', '₹${salary != null ? salary['deductions'] : '0'}', Colors.red.withValues(alpha: 0.7)),
                                Spacer(),
                                _buildAmountInfo('NET PAY', '₹${salary != null ? salary['net_salary'] : '0'}', primaryColor),
                              ],
                            ),
                            if (!isApproved && salary != null) ...[
                              const SizedBox(height: 20),
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton(
                                  onPressed: () => _approveSalary(salary['id']),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: primaryColor.withValues(alpha: 0.1),
                                    foregroundColor: primaryColor,
                                    side: BorderSide(color: primaryColor.withValues(alpha: 0.2)),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  ),
                                  child: const Text('Approve & Lock'),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _runPayrollCalculation() async {
    setState(() {});
    try {
      final now = DateTime.now();
      final profiles = await _supabase.from('profiles').select('id');
      for (var p in profiles) {
        await SalaryRepository().calculateMonthlySalary(p['id'], now.year, now.month);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Payroll synchronized for current month!')));
        setState(() {});
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Sync Error: $e')));
    }
  }

  Future<void> _approveSalary(String id) async {
    try {
      await SalaryRepository().approveSalary(id);
      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Salary approved and record locked.')));
      }
    } catch (e) {
       if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Approval Error: $e')));
    }
  }

  Widget _buildMiniStat(String label, String value, {Color color = Colors.white60}) {
    return Column(
      children: [
        Text(value, style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.bold, color: color)),
        Text(label, style: GoogleFonts.outfit(fontSize: 9, color: Colors.white38, fontWeight: FontWeight.bold)),
      ],
    );
  }

  Widget _buildAmountInfo(String label, String amount, Color amountColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.outfit(fontSize: 10, color: Colors.black26, fontWeight: FontWeight.bold, letterSpacing: 0.5),
        ),
        const SizedBox(height: 4),
        Text(
          amount,
          style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.bold, color: amountColor),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../data/services/pdf_service.dart';
import '../../data/services/export_service.dart';

class FeeManagementScreen extends StatefulWidget {
  const FeeManagementScreen({super.key});

  @override
  State<FeeManagementScreen> createState() => _FeeManagementScreenState();
}

class _FeeManagementScreenState extends State<FeeManagementScreen> {
  final _supabase = Supabase.instance.client;
  final _pdfService = PdfService();

  Future<void> _generateMonthlyFees() async {
    try {
      setState(() => _isProcessing = true);
      final activeYear = await _supabase.from('academic_years').select('id').eq('is_active', true).single();
      final students = await _supabase.from('student_academic_records')
          .select('student_id, class_name')
          .eq('academic_year_id', activeYear['id']);
      final charges = await _supabase.from('charges_panel').select().eq('academic_year_id', activeYear['id']);

      final currentMonthDate = DateTime(DateTime.now().year, DateTime.now().month, 1);
      final monthStr = currentMonthDate.toIso8601String().split('T')[0];

      int count = 0;
      for (var s in students) {
        final classCharges = charges.where((c) => c['class_name'] == s['class_name'] || c['class_name'] == 'Global').toList();
        
        final allCharges = [...classCharges];
        double total = 0;
        
        for (var c in allCharges) {
          total += (c['amount'] as num).toDouble();
        }

        // 1. Check if invoice exists to avoid double-charging the balance
        final existing = await _supabase.from('fee_invoices')
            .select()
            .eq('student_id', s['student_id'])
            .eq('month_year', monthStr)
            .maybeSingle();

        if (existing == null) {
          // Increment student's overall pending balance
          final student = await _supabase.from('students').select('current_balance').eq('id', s['student_id']).single();
          double currentBal = (student['current_balance'] as num).toDouble();
          await _supabase.from('students').update({
            'current_balance': currentBal + total,
          }).eq('id', s['student_id']);
        }

        await _supabase.from('fee_invoices').upsert({
          'student_id': s['student_id'],
          'academic_year_id': activeYear['id'],
          'month_year': monthStr,
          'total_amount': total,
          'due_amount': total,
          'status': 'unpaid',
          'metadata': {
            'generated_at': DateTime.now().toIso8601String(), 
            'charge_count': allCharges.length,
          },
        }, onConflict: 'student_id, month_year, academic_year_id');
        count++;
      }

      if (mounted) {
        setState(() => _isProcessing = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Successfully generated $count invoices!'), backgroundColor: Colors.green));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessing = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
      }
    }
  }

  Future<void> _updateLateFee(Map<String, dynamic> invoice, double newFee) async {
    try {
      final double oldFee = (invoice['late_fee_amount'] as num?)?.toDouble() ?? 0;
      final double currentDue = (invoice['due_amount'] as num).toDouble();
      final double newDue = currentDue - oldFee + newFee;

      await _supabase.from('fee_invoices').update({
        'late_fee_amount': newFee,
        'due_amount': newDue,
      }).eq('id', invoice['id']);

      // Update student balance
      final student = await _supabase.from('students').select('current_balance').eq('id', invoice['student_id']).single();
      double currentBal = (student['current_balance'] as num).toDouble();
      await _supabase.from('students').update({
        'current_balance': currentBal - oldFee + newFee,
      }).eq('id', invoice['student_id']);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Late fee updated!'), backgroundColor: Colors.green));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
    }
  }

  Future<void> _showLateFeeConfigDialog() async {
    final setting = await _supabase.from('system_settings').select().eq('id', 'late_fee_config').maybeSingle();
    final config = setting != null ? (setting['value'] as Map<String, dynamic>) : {'amount': 50, 'day_of_month': 10};
    
    final controller = TextEditingController(text: config['amount'].toString());

    if (!mounted) return;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Late Fee Configuration'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Set the monthly late fee charged after the 10th.'),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Amount (₹)', border: OutlineInputBorder()),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              final newAmount = double.tryParse(controller.text) ?? 50.0;
              await _supabase.from('system_settings').upsert({
                'id': 'late_fee_config',
                'value': {'amount': newAmount, 'day_of_month': 10}
              });
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  bool _isProcessing = false;

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        title: Text('Fee Management', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.auto_awesome),
            tooltip: 'Auto-Generate Monthly Fees',
            onPressed: () {
              showDialog(
                context: context,
                builder: (context) => AlertDialog(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                  title: Text('Generate Invoices?', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
                  content: Text('This will create monthly fee invoices for all active students by their assigned class charges.', style: GoogleFonts.outfit()),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
                    ElevatedButton(
                      onPressed: () {
                        Navigator.pop(context);
                        _generateMonthlyFees();
                      },
                      style: ElevatedButton.styleFrom(backgroundColor: primaryColor),
                      child: const Text('Confirm', style: TextStyle(color: Colors.white)),
                    ),
                  ],
                ),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Configure Late Fees',
            onPressed: _showLateFeeConfigDialog,
          ),
        ],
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
                const Icon(Icons.receipt_long_rounded, color: Colors.white70),
                const SizedBox(width: 12),
                Text(
                  'Institutional Billing Records',
                  style: GoogleFonts.outfit(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500),
                ),
                const Spacer(),
                IconButton(
                  onPressed: _exportFees,
                  icon: const Icon(Icons.file_download_rounded, color: Colors.white),
                ),
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder(
              stream: _supabase.from('fee_invoices').stream(primaryKey: ['id']).order('created_at', ascending: false),
              builder: (context, snapshot) {
                if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
                final invoices = snapshot.data as List<Map<String, dynamic>>;
                
                if (invoices.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.money_off_rounded, size: 64, color: Colors.black12),
                        const SizedBox(height: 16),
                        Text('No fee invoices found', style: GoogleFonts.outfit(color: Colors.black26)),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.all(20),
                  itemCount: invoices.length,
                  itemBuilder: (context, index) {
                    final inv = invoices[index];
                    final isPaid = inv['status'] == 'paid';
                    
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF160D0B),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.white.withOpacity(0.05)),
                      ),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                        leading: CircleAvatar(
                          backgroundColor: (isPaid ? Colors.green : Colors.orange).withOpacity(0.1),
                          child: Icon(
                            isPaid ? Icons.check_circle_rounded : Icons.pending_rounded,
                            color: isPaid ? Colors.green : Colors.orange,
                          ),
                        ),
                        title: Text(
                          'Invoice #${inv['id'].toString().substring(0, 8).toUpperCase()}',
                          style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.white),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 4),
                            Text(
                              DateFormat('MMMM yyyy').format(DateTime.parse(inv['month_year'])),
                              style: GoogleFonts.outfit(color: Colors.white38, fontSize: 13),
                            ),
                            if ((inv['late_fee_amount'] as num?) != null && inv['late_fee_amount'] > 0) ...[
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  const Icon(Icons.warning_amber_rounded, color: Colors.amber, size: 14),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Late Fee: ₹${inv['late_fee_amount']}',
                                    style: GoogleFonts.outfit(color: Colors.amber, fontSize: 12),
                                  ),
                                  const SizedBox(width: 8),
                                  GestureDetector(
                                    onTap: () => _updateLateFee(inv, 0),
                                    child: const Text('REMOVE', style: TextStyle(color: Colors.red, fontSize: 10, fontWeight: FontWeight.bold)),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '₹${inv['due_amount']}',
                              style: GoogleFonts.outfit(
                                fontWeight: FontWeight.w900,
                                fontSize: 16,
                                color: isPaid ? Colors.green : primaryColor,
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              icon: const Icon(Icons.picture_as_pdf_outlined, color: Colors.redAccent),
                              onPressed: () async {
                                // PDF Logic
                              },
                            ),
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
  Future<void> _exportFees() async {
    try {
      final data = await _supabase.from('fee_invoices').select('*, students(full_name)').order('created_at', ascending: false);
      final invoices = List<Map<String, dynamic>>.from(data);
      
      final headers = ['Date', 'Student', 'Amount', 'Status'];
      final rows = invoices.map((inv) => [
        inv['month_year'],
        inv['students'] != null ? inv['students']['full_name'] : 'Unknown',
        inv['total_amount'],
        inv['status'],
      ]).toList();

      await ExportService().exportToCsv(filename: 'Fee_Report', headers: headers, rows: rows);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Export failed: $e')));
    }
  }
}

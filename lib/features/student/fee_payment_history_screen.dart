import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'dart:io';
import '../../data/services/pdf_service.dart';
import '../../core/constants/app_constants.dart';

class FeePaymentHistoryScreen extends StatefulWidget {
  final String studentId;
  final String studentName;

  const FeePaymentHistoryScreen({super.key, required this.studentId, required this.studentName});

  @override
  State<FeePaymentHistoryScreen> createState() => _FeePaymentHistoryScreenState();
}

class _FeePaymentHistoryScreenState extends State<FeePaymentHistoryScreen> {
  final _supabase = Supabase.instance.client;
  bool _isLoading = false;

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.studentName, style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
      ),
      body: StreamBuilder(
            stream: _supabase.from('fee_payments').stream(primaryKey: ['id']).eq('student_id', widget.studentId).order('payment_date', ascending: false),
            builder: (context, snapshot) {
              if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
              final payments = snapshot.data!;

              return Column(
                children: [
                  _buildBalanceHeader(primaryColor),
                  Expanded(
                    child: payments.isEmpty 
                      ? Center(child: Text('No payment history found.', style: GoogleFonts.outfit(color: Colors.white24)))
                      : ListView.builder(
                          padding: const EdgeInsets.all(20),
                          itemCount: payments.length,
                          itemBuilder: (context, index) {
                            final p = payments[index];
                            return _PaymentCard(payment: p, studentName: widget.studentName);
                          },
                        ),
                  ),
                ],
              );
            },
          ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: primaryColor,
        onPressed: () => _showPaymentDialog(),
        icon: const Icon(Icons.add_card_rounded, color: Colors.black),
        label: Text('Record Payment', style: GoogleFonts.outfit(color: Colors.black, fontWeight: FontWeight.bold)),
      ),
    );
  }

  Widget _buildBalanceHeader(Color color) {
    return FutureBuilder(
      future: _supabase.from('students').select('current_balance').eq('id', widget.studentId).single(),
      builder: (context, snapshot) {
        final balance = snapshot.data?['current_balance'] ?? 0.0;
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: color,
            borderRadius: const BorderRadius.only(bottomLeft: Radius.circular(32), bottomRight: Radius.circular(32)),
          ),
          child: Column(
            children: [
              Text('CURRENT PENDING BALANCE', style: GoogleFonts.outfit(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 1)),
              const SizedBox(height: 8),
              Text('₹${balance.toStringAsFixed(2)}', style: GoogleFonts.outfit(color: Colors.white, fontSize: 32, fontWeight: FontWeight.bold)),
            ],
          ),
        );
      },
    );
  }

  void _showPaymentDialog() {
    final amountController = TextEditingController();
    final modeController = TextEditingController(text: 'Cash');
    final descController = TextEditingController();
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('New Fee Payment'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: amountController, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Amount Paid (₹)')),
            TextField(controller: modeController, decoration: const InputDecoration(labelText: 'Payment Mode (Cash/UPI/Bank)')),
            TextField(controller: descController, decoration: const InputDecoration(labelText: 'Description (Optional)')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => _processPayment(amountController.text, modeController.text, descController.text),
            child: const Text('Submit Payment'),
          ),
        ],
      ),
    );
  }

  Future<void> _processPayment(String amountStr, String mode, String desc) async {
    final amountPaid = double.tryParse(amountStr) ?? 0;
    if (amountPaid <= 0) return;

    setState(() => _isLoading = true);
    Navigator.pop(context);

    try {
      // 1. Fetch Student, Parent & Class Details
      final student = await _supabase.from('students').select('*, parents(*)').eq('id', widget.studentId).single();
      final academic = await _supabase.from('student_academic_records').select('class_name').eq('student_id', widget.studentId).maybeSingle();
      
      final String className = academic?['class_name'] ?? 'General';
      final double previousBalance = (student['current_balance'] as num).toDouble();
      final double remainingBalance = previousBalance - amountPaid;
      final parent = student['parents'];
      
      if (remainingBalance < 0 && previousBalance > 0) {
         // Allow overpayment if balance is small? 
         // For now, strict check as per user objective
         throw Exception('Payment exceeds current balance.');
      }

      // 2. Save Payment Record
      final payment = await _supabase.from('fee_payments').insert({
        'student_id': widget.studentId,
        'payment_date': DateTime.now().toIso8601String().split('T')[0],
        'payment_mode': mode,
        'amount_paid': amountPaid,
        'previous_balance': previousBalance,
        'remaining_balance': remainingBalance,
        'description': desc,
      }).select().single();

      // 3. Update Student Balance
      await _supabase.from('students').update({
        'current_balance': remainingBalance,
      }).eq('id', widget.studentId);

      // 4. Generate Receipt PDF
      final pdfFile = await PdfService().generateFeeAcknowledgment(
        schoolName: AppConstants.schoolName,
        studentName: widget.studentName,
        className: className,
        parentName: parent['parent_name'],
        paymentDate: DateFormat('dd-MM-yyyy').format(DateTime.now()),
        paymentMode: mode,
        transactionId: payment['id'].toString().substring(0, 8).toUpperCase(),
        amountPaid: amountPaid,
        remainingBalance: remainingBalance,
      );

      // 5. Send WhatsApp Message (Sharing PDF link + Text)
      final whatsappMessage = '''
Dear Parent (${parent['parent_name']}),

Payment received successfully for:
Student: ${widget.studentName}
Amount Paid: ₹${amountPaid.toStringAsFixed(2)}
Payment Date: ${DateFormat('dd-MM-yyyy').format(DateTime.now())}
Remaining Balance: ₹${remainingBalance.toStringAsFixed(2)}

Thank you,
${AppConstants.schoolName}
''';

      await Share.shareXFiles([XFile(pdfFile.path)], text: whatsappMessage);

      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Payment Failed: $e'), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }
}

class _PaymentCard extends StatelessWidget {
  final Map<String, dynamic> payment;
  final String studentName;

  const _PaymentCard({required this.payment, required this.studentName});

  @override
  Widget build(BuildContext context) {
    final date = DateTime.parse(payment['payment_date']);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF160D0B),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.05)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(DateFormat('dd MMM, yyyy').format(date), style: const TextStyle(color: Colors.white38, fontSize: 11)),
                  Text(payment['payment_mode'], style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white)),
                ],
              ),
              Text('₹${payment['amount_paid']}', style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.w900, color: Colors.greenAccent)),
            ],
          ),
          const Divider(height: 24, color: Colors.white10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Balance: ₹${payment['remaining_balance']}', style: const TextStyle(color: Colors.white38, fontSize: 12)),
              IconButton(
                icon: const Icon(Icons.share_outlined, color: Colors.blueAccent, size: 20),
                onPressed: () {
                  // Re-share or re-generate logic
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

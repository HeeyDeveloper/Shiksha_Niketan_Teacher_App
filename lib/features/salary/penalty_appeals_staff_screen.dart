import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../data/services/notification_service.dart';
import '../../data/repositories/salary_slip_repository.dart';

class PenaltyAppealsStaffScreen extends StatefulWidget {
  const PenaltyAppealsStaffScreen({super.key});

  @override
  State<PenaltyAppealsStaffScreen> createState() => _PenaltyAppealsStaffScreenState();
}

class _PenaltyAppealsStaffScreenState extends State<PenaltyAppealsStaffScreen> {
  final _supabase = Supabase.instance.client;
  final _slipRepository = SalarySlipRepository();
  bool _isLoading = true;
  List<Map<String, dynamic>> _appeals = [];
  List<SalarySlipModel> _recentSlips = [];

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  Future<void> _fetchData() async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) return;

      // Fetch existing appeals
      final appealsData = await _supabase
          .from('penalty_appeals')
          .select()
          .eq('user_id', user.id)
          .order('created_at', ascending: false);

      // Fetch recent slips to appeal against
      final slipsData = await _slipRepository.fetchAllForTeacher(user.id);

      if (mounted) {
        setState(() {
          _appeals = List<Map<String, dynamic>>.from(appealsData);
          _recentSlips = slipsData;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _submitAppeal(String slipId, double amount, String reason, String type) async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) return;

      await _supabase.from('penalty_appeals').insert({
        'user_id': user.id,
        'salary_id': slipId,
        'penalty_type': type,
        'amount': amount,
        'appeal_reason': reason,
        'status': 'pending',
      });

      // Notify Admins
      final teacherName = user.email?.split('@')[0].toUpperCase() ?? 'Staff';
      await NotificationService().notifyAdmins(
        title: 'New Penalty Appeal',
        message: '$teacherName has submitted a new justification for review.',
        type: 'penalty_appeal_submission',
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Appeal submitted for review'), backgroundColor: Colors.green)
        );
        _fetchData();
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Submission failed: $e'), backgroundColor: Colors.red));
    }
  }

  void _showAddAppealDialog() {
    if (_recentSlips.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No salary slips found to appeal against.')));
      return;
    }

    String? selectedSlipId;
    final reasonController = TextEditingController();
    final amountController = TextEditingController();
    String? selectedType;
    List<Map<String, dynamic>> availableDeductions = [];

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: const Color(0xFF160D0B),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: BorderSide(color: Colors.white.withOpacity(0.1))),
          title: Text('Appeal a Deduction', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  dropdownColor: const Color(0xFF160D0B),
                  style: GoogleFonts.outfit(color: Colors.white),
                  decoration: _inputDecoration('Select Salary Slip'),
                  items: _recentSlips.map((s) => DropdownMenuItem(
                    value: s.id,
                    child: Text(DateFormat('MMMM yyyy').format(s.payPeriod.startDate)),
                  )).toList(),
                  onChanged: (v) async {
                    if (v == null) return;
                    // Fetch deductions for this slip
                    final res = await _supabase
                        .from('salary_deductions')
                        .select()
                        .eq('salary_slip_id', v);
                    
                    setDialogState(() {
                      selectedSlipId = v;
                      availableDeductions = List<Map<String, dynamic>>.from(res);
                      selectedType = null;
                      amountController.clear();
                    });
                  },
                ),
                const SizedBox(height: 16),
                if (selectedSlipId != null) ...[
                  if (availableDeductions.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text('No deductions found for this slip.', style: GoogleFonts.outfit(color: Colors.redAccent, fontSize: 12)),
                    )
                  else
                    DropdownButtonFormField<String>(
                      dropdownColor: const Color(0xFF160D0B),
                      style: GoogleFonts.outfit(color: Colors.white),
                      value: selectedType,
                      decoration: _inputDecoration('Penalty Type'),
                      items: availableDeductions.map((d) => DropdownMenuItem<String>(
                        value: d['category'] as String, 
                        child: Text(d['category'].toString().replaceAll('_', ' ').toUpperCase())
                      )).toList(),
                      onChanged: (v) {
                        final ded = availableDeductions.firstWhere((d) => d['category'] == v);
                        setDialogState(() {
                          selectedType = v;
                          amountController.text = ded['amount'].toString();
                        });
                      },
                    ),
                  const SizedBox(height: 16),
                ],
                TextField(
                  controller: amountController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(color: Colors.white),
                  decoration: _inputDecoration('Penalty Amount (₹)'),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: reasonController,
                  maxLines: 3,
                  style: const TextStyle(color: Colors.white),
                  decoration: _inputDecoration('Justification / Reason'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: Text('Cancel', style: GoogleFonts.outfit(color: Colors.white38))),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Theme.of(context).primaryColor, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              onPressed: () {
                if (selectedSlipId != null && selectedType != null && reasonController.text.isNotEmpty && amountController.text.isNotEmpty) {
                  Navigator.pop(context);
                  _submitAppeal(selectedSlipId!, double.parse(amountController.text), reasonController.text, selectedType!);
                }
              },
              child: Text('Submit Request', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: Colors.white38),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.white.withOpacity(0.1))),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Theme.of(context).primaryColor)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final userId = _supabase.auth.currentUser?.id;

    return Scaffold(
      backgroundColor: const Color(0xFF160D0B),
      appBar: AppBar(
        title: Text('Deductions & Appeals', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: userId == null
          ? const Center(child: Text('User not logged in'))
          : StreamBuilder<List<Map<String, dynamic>>>(
              stream: _supabase
                  .from('penalty_appeals')
                  .stream(primaryKey: ['id'])
                  .eq('user_id', userId),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting && _recentSlips.isEmpty) {
                  return const Center(child: CircularProgressIndicator());
                }

                final myAppeals = (snapshot.data ?? [])
                  ..sort((a, b) => (b['created_at'] ?? '').compareTo(a['created_at'] ?? ''));

                if (myAppeals.isEmpty) {
                  return _buildEmptyState();
                }

                return _buildAppealsList(myAppeals);
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddAppealDialog,
        icon: const Icon(Icons.add_comment_rounded),
        label: Text('New Appeal', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.gavel_rounded, size: 64, color: Colors.white.withOpacity(0.05)),
          const SizedBox(height: 16),
          Text('No active appeals found.', style: GoogleFonts.outfit(color: Colors.white24)),
          const SizedBox(height: 8),
          Text('Appeal your penalties for review.', style: GoogleFonts.outfit(color: Colors.white12, fontSize: 12)),
        ],
      ),
    );
  }

  Widget _buildAppealsList(List<Map<String, dynamic>> appeals) {
    return ListView.builder(
      padding: const EdgeInsets.all(20),
      itemCount: appeals.length,
      itemBuilder: (context, index) {
        final appeal = appeals[index];
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.03),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withOpacity(0.05)),
          ),
          child: ExpansionTile(
            leading: _buildStatusIcon(appeal['status']),
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    appeal['penalty_type'].toString().replaceAll('_', ' ').toUpperCase(),
                    style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                ),
                Text(
                  appeal['status'] == 'approved' && appeal['approved_amount'] != null
                      ? '₹${appeal['approved_amount']} / ₹${appeal['amount']}'
                      : '₹${appeal['amount']}',
                  style: GoogleFonts.outfit(
                    color: appeal['status'] == 'approved' ? Colors.green : Colors.white70,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
            subtitle: Text(
              'Submitted on ${DateFormat('MMM dd, yyyy').format(DateTime.parse(appeal['created_at']))}',
              style: GoogleFonts.outfit(color: Colors.white38, fontSize: 11),
            ),
            childrenPadding: const EdgeInsets.all(16),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _infoSection('Justification', appeal['appeal_reason']),
                    if (appeal['admin_response'] != null) ...[
                      const SizedBox(height: 12),
                      _infoSection('Admin Response', appeal['admin_response'], isHighlight: true),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _infoSection(String title, String content, {bool isHighlight = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title.toUpperCase(), style: GoogleFonts.outfit(color: isHighlight ? const Color(0xFFF2A23A) : Colors.white24, fontWeight: FontWeight.bold, fontSize: 10)),
        const SizedBox(height: 4),
        Text(content, style: GoogleFonts.outfit(color: isHighlight ? Colors.white : Colors.white70, fontSize: 13)),
      ],
    );
  }

  Widget _buildStatusIcon(String? status) {
    Color color = Colors.orange;
    IconData icon = Icons.pending_rounded;
    if (status == 'approved') {
      color = Colors.green;
      icon = Icons.check_circle_rounded;
    } else if (status == 'rejected') {
      color = Colors.red;
      icon = Icons.cancel_rounded;
    }

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(color: color.withOpacity(0.1), shape: BoxShape.circle),
      child: Icon(icon, color: color, size: 20),
    );
  }
}

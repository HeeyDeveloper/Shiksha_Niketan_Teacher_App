import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../data/repositories/salary_slip_repository.dart';
import '../../data/services/pdf_service.dart';
import '../../data/services/school_settings_service.dart';
import '../../data/services/notification_service.dart';

class TeacherSalarySlipsScreen extends StatefulWidget {
  const TeacherSalarySlipsScreen({super.key});

  @override
  State<TeacherSalarySlipsScreen> createState() => _TeacherSalarySlipsScreenState();
}

class _TeacherSalarySlipsScreenState extends State<TeacherSalarySlipsScreen> {
  final _supabase = Supabase.instance.client;
  final _repository = SalarySlipRepository();
  final _pdfService = PdfService();
  bool _isLoading = true;
  List<SalarySlipModel> _slips = [];
  Map<String, List<SalarySlipModel>> _groupedSlips = {};
  Map<String, Map<String, dynamic>> _academicYears = {};

  @override
  void initState() {
    super.initState();
    _fetchSlips();
  }

  Future<void> _fetchSlips() async {
    try {
      final user = _supabase.auth.currentUser;
      if (user != null) {
        // 1. Fetch academic years
        final yearsData = await _supabase.from('academic_years').select().order('start_date', ascending: false);
        final yearMap = {for (var y in (yearsData as List)) y['id'].toString(): y as Map<String, dynamic>};

        // 2. Fetch slips
        final slipsData = await _repository.fetchAllForTeacher(user.id);
        
        // 3. Group slips
        final grouped = <String, List<SalarySlipModel>>{};
        for (var slip in slipsData) {
          String groupName = 'Unknown Year';
          if (slip.academicYearId != null && yearMap.containsKey(slip.academicYearId)) {
            groupName = yearMap[slip.academicYearId]!['year_name'];
          } else {
            // Fallback for old slips: Find by date range
            final match = yearMap.values.where((y) {
              final start = DateTime.parse(y['start_date']);
              final end = DateTime.parse(y['end_date']);
              return slip.payPeriod.startDate.isAfter(start.subtract(const Duration(days: 1))) && 
                     slip.payPeriod.startDate.isBefore(end.add(const Duration(days: 1)));
            });
            if (match.isNotEmpty) {
              groupName = match.first['year_name'];
            } else {
               groupName = DateFormat('yyyy').format(slip.payPeriod.startDate);
            }
          }
          
          grouped.putIfAbsent(groupName, () => []).add(slip);
        }

        if (mounted) {
          setState(() {
            _slips = slipsData;
            _groupedSlips = grouped;
            _academicYears = yearMap;
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _submitAppeal(String slipId, String reason, double amount) async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) return;

      await _supabase.from('penalty_appeals').insert({
        'user_id': user.id,
        'salary_id': slipId, // Note: slip['id'] in the UI is actually the salary_id from the repo
        'penalty_type': 'phone_usage',
        'amount': amount,
        'appeal_reason': reason,
        'status': 'pending',
      });

      // Notify Admins
      final teacherName = _supabase.auth.currentUser?.email?.split('@')[0].toUpperCase() ?? 'A staff member';
      await NotificationService().notifyAdmins(
        title: 'New Penalty Appeal',
        message: '$teacherName has appealed a penalty regarding slip $slipId.',
        type: 'penalty_appeal',
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Appeal submitted successfully!'), backgroundColor: Colors.green));
        _fetchSlips();
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Appeal failed: $e'), backgroundColor: Colors.red));
    }
  }

  void _showAppealDialog(Map<String, dynamic> slip) {
    final reasonController = TextEditingController();
    const amount = 50.0; // Default phone usage penalty

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Appeal Penalty'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Penalty Amount: ₹$amount'),
            const SizedBox(height: 16),
            TextField(
              controller: reasonController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Reason for Appeal',
                border: OutlineInputBorder(),
                hintText: 'e.g., Emergency call from home',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              if (reasonController.text.isNotEmpty) {
                Navigator.pop(context);
                _submitAppeal(slip['id'], reasonController.text, amount);
              }
            },
            child: const Text('Submit Appeal'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(title: Text('My Salary Slips', style: GoogleFonts.outfit())),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _groupedSlips.isEmpty
              ? _buildEmptyState()
              : ListView(
                  padding: const EdgeInsets.all(20),
                  children: _groupedSlips.entries.map((entry) {
                    final yearName = entry.key;
                    final slips = entry.value;

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(bottom: 16, top: 8),
                          child: Text(
                            'Academic Year: $yearName',
                            style: GoogleFonts.outfit(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: primaryColor.withOpacity(0.8),
                              letterSpacing: 1.2,
                            ),
                          ),
                        ),
                        ...slips.map((slip) {
                          final startDate = slip.payPeriod.startDate;
                          final monthName = DateFormat('MMMM yyyy').format(startDate);
                          
                          return Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            decoration: BoxDecoration(
                              color: const Color(0xFF160D0B),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: Colors.white.withOpacity(0.05)),
                            ),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: primaryColor.withOpacity(0.1),
                                child: Icon(Icons.receipt_long_rounded, color: primaryColor),
                              ),
                              title: Text(monthName, style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white)),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Net Pay: ₹${slip.totals.netPay.toStringAsFixed(2)}', style: GoogleFonts.outfit(color: Colors.white38)),
                                ],
                              ),
                              trailing: IconButton(
                                icon: const Icon(Icons.download_rounded, color: Colors.white70),
                                onPressed: () => _downloadSlip(slip),
                              ),
                            ),
                          );
                        }),
                        const SizedBox(height: 20),
                      ],
                    );
                  }).toList(),
                ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.receipt_outlined, size: 64, color: Colors.white10),
          const SizedBox(height: 16),
          Text('No salary slips generated yet.', style: GoogleFonts.outfit(color: Colors.white24)),
        ],
      ),
    );
  }

  Future<void> _downloadSlip(SalarySlipModel slip) async {
    try {
      final settings = await _supabase.from('school_settings').select().single();
      final school = SchoolSettingsModel.fromJson(settings);
      
      final file = await _pdfService.generateSalarySlip(
        slip: slip,
        school: school,
      );
      await Share.shareXFiles([XFile(file.path)], text: 'My Salary Slip - ${slip.employee.firstName}');
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Download failed: $e')));
    }
  }

  bool _canAppeal(Map<String, dynamic> slip) {
    // Simplified: Allow appeal if deductions exist and no appeal exists yet
    // In a real app, we'd check metadata for 'phone_penalty_applied'
    final deductions = (slip['total_deductions'] as num?)?.toDouble() ?? 0;
    return deductions >= 50 && slip['appeal_status'] == null;
  }

  Widget _buildAppealStatus(Map<String, dynamic> slip) {
    final status = slip['appeal_status'];
    if (status == null) return const SizedBox.shrink();

    Color color = Colors.orange;
    if (status == 'approved') color = Colors.green;
    if (status == 'rejected') color = Colors.red;

    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        'Appeal: ${status.toUpperCase()}',
        style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.bold),
      ),
    );
  }
}

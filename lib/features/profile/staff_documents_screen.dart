import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../data/repositories/salary_slip_repository.dart';
import '../../data/repositories/hr_lifecycle_repository.dart';
import '../../data/services/pdf_service.dart';
import '../../data/services/school_settings_service.dart';

class StaffDocumentsScreen extends StatefulWidget {
  const StaffDocumentsScreen({super.key});

  @override
  State<StaffDocumentsScreen> createState() => _StaffDocumentsScreenState();
}

class _StaffDocumentsScreenState extends State<StaffDocumentsScreen> {
  final _supabase = Supabase.instance.client;
  final _salaryRepo = SalarySlipRepository();
  final _hrRepo = HrLifecycleRepository();
  final _pdfService = PdfService();
  
  bool _isLoading = true;
  Map<String, List<SalarySlipModel>> _groupedSlips = {};
  List<Map<String, dynamic>> _officialDocs = [];

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  Future<void> _fetchData() async {
    try {
      final user = _supabase.auth.currentUser;
      if (user != null) {
        // 1. Fetch academic years
        final yearsData = await _supabase.from('academic_years').select().order('start_date', ascending: false);
        final yearMap = {for (var y in (yearsData as List)) y['id'].toString(): y as Map<String, dynamic>};

        // 2. Fetch slips
        final slipsData = await _salaryRepo.fetchAllForTeacher(user.id);
        
        // 3. Group slips
        final grouped = <String, List<SalarySlipModel>>{};
        for (var slip in slipsData) {
          String groupName = 'Unknown Year';
          if (slip.academicYearId != null && yearMap.containsKey(slip.academicYearId)) {
            groupName = yearMap[slip.academicYearId]!['year_name'];
          } else {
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

        // 4. Fetch official documents
        final officialDocsData = await _hrRepo.fetchStaffDocuments(user.id);

        if (mounted) {
          setState(() {
            _groupedSlips = grouped;
            _officialDocs = officialDocsData;
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        title: Text('My Documents', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
      ),
      body: RefreshIndicator(
        onRefresh: _fetchData,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  // Official Documents Section
                  if (_officialDocs.isNotEmpty) ...[
                    _buildSectionHeader('Official Documents', Icons.file_present_rounded),
                    const SizedBox(height: 12),
                    ..._officialDocs.map((doc) => _buildOfficialDocCard(doc)),
                    const SizedBox(height: 32),
                  ],

                  // Salary Slips Section
                  if (_groupedSlips.isNotEmpty) ...[
                    _buildSectionHeader('Salary Slips', Icons.receipt_long_rounded),
                    const SizedBox(height: 12),
                    ..._groupedSlips.entries.map((entry) => _buildSalaryYearGroup(entry.key, entry.value, primaryColor)),
                  ],

                  if (_officialDocs.isEmpty && _groupedSlips.isEmpty)
                    _buildEmptyState(),
                ],
              ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 20, color: Theme.of(context).primaryColor),
        const SizedBox(width: 8),
        Text(
          title.toUpperCase(),
          style: GoogleFonts.outfit(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.2,
            color: Theme.of(context).primaryColor.withValues(alpha: 0.8),
          ),
        ),
      ],
    );
  }

  Widget _buildOfficialDocCard(Map<String, dynamic> doc) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF160D0B),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: ListTile(
        leading: const CircleAvatar(
          backgroundColor: Colors.redAccent,
          child: Icon(Icons.picture_as_pdf_outlined, color: Colors.white, size: 20),
        ),
        title: Text(
          (doc['title'] ?? 'Document').toString(),
          style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white),
        ),
        subtitle: Text(
          'Type: ${(doc['document_type'] ?? 'Official').toString().replaceAll('_', ' ').toUpperCase()}',
          style: const TextStyle(color: Colors.white38, fontSize: 11),
        ),
        onTap: () async {
          final storagePath = (doc['storage_path'] ?? '').toString();
          if (storagePath.isNotEmpty) {
            final signedUrl = await _hrRepo.getSignedUrl(storagePath);
            if (signedUrl.isNotEmpty) {
              final uri = Uri.parse(signedUrl);
              if (await canLaunchUrl(uri)) {
                await launchUrl(uri, mode: LaunchMode.externalApplication);
              } else {
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Could not open document.')),
                );
              }
            } else {
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Error generating secure link.')),
              );
            }
          }
        },
        trailing: const Icon(Icons.open_in_new_rounded, color: Colors.white38, size: 20),
      ),
    );
  }

  Widget _buildSalaryYearGroup(String yearName, List<SalarySlipModel> slips, Color primaryColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12, top: 4),
          child: Text(
            'Academic Year: $yearName',
            style: GoogleFonts.outfit(
              fontSize: 12,
              color: Colors.white38,
            ),
          ),
        ),
        ...slips.map((slip) => _buildSalarySlipCard(slip, primaryColor)),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildSalarySlipCard(SalarySlipModel slip, Color primaryColor) {
    final monthName = DateFormat('MMMM yyyy').format(slip.payPeriod.startDate);
    
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF160D0B),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: primaryColor.withValues(alpha: 0.1),
          child: Icon(Icons.receipt_long_rounded, color: primaryColor, size: 20),
        ),
        title: Text(monthName, style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white)),
        subtitle: Text('Net Pay: ₹${slip.totals.netPay.toStringAsFixed(2)}', style: const TextStyle(color: Colors.white38, fontSize: 11)),
        trailing: IconButton(
          icon: const Icon(Icons.download_rounded, color: Colors.white70, size: 20),
          onPressed: () => _downloadSlip(slip),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(height: 60),
          const Icon(Icons.folder_off_outlined, size: 64, color: Colors.white10),
          const SizedBox(height: 16),
          Text('No documents found.', style: GoogleFonts.outfit(color: Colors.white24)),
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
}
